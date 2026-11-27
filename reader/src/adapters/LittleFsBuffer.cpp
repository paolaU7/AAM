#include "LittleFsBuffer.h"

#include <Arduino.h>
#include <LittleFS.h>
#include <ArduinoJson.h>

// Definición out-of-line requerida por C++14 (GCC 8.4 Xtensa)
constexpr char LittleFsBuffer::PENDING_DIR[];
constexpr char LittleFsBuffer::QUARANTINE_DIR[];
constexpr uint16_t LittleFsBuffer::MAX_QUARANTINE;

namespace {

constexpr char kJsonExt[] = ".json";
constexpr char kTmpExt[] = ".tmp";

bool endsWith(const std::string& s, const char* suffix) {
    const size_t n = strlen(suffix);
    return s.size() >= n && s.compare(s.size() - n, n, suffix) == 0;
}

// Según la versión del core, File::name() devuelve el nombre o la ruta
// completa: se toma siempre lo que sigue a la última barra.
std::string baseName(const char* name) {
    std::string s(name ? name : "");
    const size_t slash = s.find_last_of('/');
    return slash == std::string::npos ? s : s.substr(slash + 1);
}

} // namespace

// ---------------------------------------------------------------------------

std::string LittleFsBuffer::filePath(const std::string& recordId) const {
    return std::string(PENDING_DIR) + "/" + recordId + kJsonExt;
}

// ---------------------------------------------------------------------------

bool LittleFsBuffer::begin() {
    // formatOnFail = true: si la partición no tiene filesystem, la formatea
    // automáticamente. Esto ocurre solo la primera vez que se usa el ESP32.
    if (!LittleFS.begin(true)) {
        Serial.println("[Buffer] Error crítico al montar LittleFS.");
        return false;
    }

    // Crear directorios de pendientes y de cuarentena si no existen
    if (!LittleFS.exists(PENDING_DIR)) {
        LittleFS.mkdir(PENDING_DIR);
    }
    if (!LittleFS.exists(QUARANTINE_DIR)) {
        LittleFS.mkdir(QUARANTINE_DIR);
    }

    Serial.printf("[Buffer] LittleFS montado. Pendientes: %d. En cuarentena: %d\n",
                  pendingCount(), quarantineCount());
    return true;
}

// ---------------------------------------------------------------------------

bool LittleFsBuffer::saveRecord(const AttendanceRecord& record) {
    const std::string path = filePath(record.recordId);
    const std::string tmpPath = std::string(PENDING_DIR) + "/" + record.recordId + kTmpExt;

    File file = LittleFS.open(tmpPath.c_str(), "w");
    if (!file) {
        Serial.printf("[Buffer] Error al crear archivo: %s\n", tmpPath.c_str());
        return false;
    }

    // Serializar con ArduinoJson (mismos nombres que el POST al backend, más
    // los datos locales para reconstruir la hora y la trazabilidad)
    JsonDocument doc;
    doc["record_id"] = record.recordId;
    if (!record.tagUid.empty()) {
        doc["tag_uid"] = record.tagUid;
    }
    if (!record.dni.empty()) {
        doc["dni"] = record.dni;
    }
    doc["device_id"] = record.deviceId;
    if (!record.recordedAt.empty()) {
        doc["recorded_at"] = record.recordedAt;
    }
    doc["boot_id"]   = record.bootId;
    doc["uptime_ms"] = record.uptimeMs;
    if (record.timeReconstructed) {
        doc["time_reconstructed"] = true;
    }

    size_t bytesWritten = serializeJson(doc, file);
    file.close();

    if (bytesWritten == 0) {
        Serial.printf("[Buffer] Error al escribir JSON: %s\n", tmpPath.c_str());
        LittleFS.remove(tmpPath.c_str());
        return false;
    }

    // rename reemplaza el destino si existe (actualización de un pendiente).
    if (!LittleFS.rename(tmpPath.c_str(), path.c_str())) {
        Serial.printf("[Buffer] Error al confirmar archivo: %s\n", path.c_str());
        LittleFS.remove(tmpPath.c_str());
        return false;
    }

    Serial.printf("[Buffer] Registro guardado: %s (%d bytes)\n",
                  record.recordId.c_str(), bytesWritten);
    return true;
}

// ---------------------------------------------------------------------------

bool LittleFsBuffer::hasPendingRecords() {
    File dir = LittleFS.open(PENDING_DIR);
    if (!dir || !dir.isDirectory()) {
        return false;
    }

    File entry = dir.openNextFile();
    bool hasPending = (entry) ? true : false;
    entry.close();
    dir.close();
    return hasPending;
}

// ---------------------------------------------------------------------------

size_t LittleFsBuffer::listPending(std::vector<std::string>& outIds, size_t maxIds) {
    File dir = LittleFS.open(PENDING_DIR);
    if (!dir || !dir.isDirectory()) {
        return 0;
    }

    // Los .tmp se juntan aparte y se mueven después de cerrar el directorio:
    // renombrar mientras se recorre puede saltear o repetir entradas.
    std::vector<std::string> interrupted;
    size_t added = 0;
    File entry = dir.openNextFile();
    while (entry && added < maxIds) {
        const std::string name = baseName(entry.name());
        entry.close();
        if (endsWith(name, kJsonExt)) {
            outIds.push_back(name.substr(0, name.size() - strlen(kJsonExt)));
            added++;
        } else if (endsWith(name, kTmpExt)) {
            interrupted.push_back(name);
        }
        entry = dir.openNextFile();
    }
    entry.close();
    dir.close();

    for (const std::string& name : interrupted) {
        const std::string id = name.substr(0, name.size() - strlen(kTmpExt));
        moveToQuarantine(name, id, 0, "escritura interrumpida (corte de energia al guardar)");
    }
    return added;
}

// ---------------------------------------------------------------------------

bool LittleFsBuffer::loadRecord(const std::string& recordId, AttendanceRecord& outRecord) {
    const std::string path = filePath(recordId);
    File file = LittleFS.open(path.c_str(), "r");
    if (!file) {
        return false;
    }

    // Deserializar el JSON del archivo
    JsonDocument doc;
    DeserializationError error = deserializeJson(doc, file);
    file.close();

    if (error) {
        Serial.printf("[Buffer] Error al parsear JSON de %s: %s\n",
                      recordId.c_str(), error.c_str());
        return false;
    }
    if (!doc["tag_uid"].is<const char*>() && !doc["dni"].is<const char*>()) {
        Serial.printf("[Buffer] %s no tiene tarjeta ni DNI.\n", recordId.c_str());
        return false;
    }

    AttendanceRecord record;
    record.recordId   = doc["record_id"].is<const char*>() ? doc["record_id"].as<std::string>() : recordId;
    record.tagUid     = doc["tag_uid"].is<const char*>() ? doc["tag_uid"].as<std::string>() : "";
    record.dni        = doc["dni"].is<const char*>() ? doc["dni"].as<std::string>() : "";
    record.deviceId   = doc["device_id"].is<const char*>() ? doc["device_id"].as<std::string>() : "";
    record.recordedAt = doc["recorded_at"].is<const char*>() ? doc["recorded_at"].as<std::string>() : "";
    record.bootId     = doc["boot_id"] | 0U;
    record.uptimeMs   = doc["uptime_ms"] | 0U;
    record.timeReconstructed = doc["time_reconstructed"] | false;

    outRecord = record;
    return true;
}

// ---------------------------------------------------------------------------

bool LittleFsBuffer::deleteRecord(const std::string& recordId) {
    std::string path = filePath(recordId);

    if (!LittleFS.exists(path.c_str())) {
        // Ya no existe — considerarlo éxito (idempotente)
        return true;
    }

    if (LittleFS.remove(path.c_str())) {
        Serial.printf("[Buffer] Registro eliminado: %s\n", recordId.c_str());
        return true;
    }

    Serial.printf("[Buffer] Error al eliminar: %s\n", path.c_str());
    return false;
}

// ---------------------------------------------------------------------------

bool LittleFsBuffer::quarantineRecord(const std::string& recordId, int httpCode, const std::string& reason) {
    return moveToQuarantine(recordId + kJsonExt, recordId, httpCode, reason);
}

bool LittleFsBuffer::moveToQuarantine(const std::string& fileName, const std::string& recordId,
                                      int httpCode, const std::string& reason) {
    if (quarantineCount() >= MAX_QUARANTINE) {
        Serial.printf("[Buffer] CUARENTENA LLENA (%u). %s queda pendiente: revisar y vaciar /quarantine.\n",
                      MAX_QUARANTINE, recordId.c_str());
        return false;
    }

    const std::string from = std::string(PENDING_DIR) + "/" + fileName;
    const std::string to = std::string(QUARANTINE_DIR) + "/" + recordId + kJsonExt;

    // El archivo se mueve intacto: si estaba dañado, se conserva tal cual
    // para poder recuperarlo a mano.
    if (!LittleFS.rename(from.c_str(), to.c_str())) {
        Serial.printf("[Buffer] Error al mover a cuarentena: %s\n", from.c_str());
        return false;
    }

    // Motivo al lado. Si esto falla el registro igual quedó a salvo.
    const std::string whyPath = std::string(QUARANTINE_DIR) + "/" + recordId + ".why";
    File why = LittleFS.open(whyPath.c_str(), "w");
    if (why) {
        JsonDocument doc;
        doc["http_code"] = httpCode;
        doc["reason"]    = reason;
        doc["file"]      = fileName;
        doc["millis"]    = millis();
        serializeJson(doc, why);
        why.close();
    }

    Serial.printf("[Buffer] %s en cuarentena (HTTP %d): %s\n",
                  recordId.c_str(), httpCode, reason.c_str());
    return true;
}

// ---------------------------------------------------------------------------

uint16_t LittleFsBuffer::countFiles(const char* dirPath, const char* suffix) {
    File dir = LittleFS.open(dirPath);
    if (!dir || !dir.isDirectory()) {
        return 0;
    }

    uint16_t count = 0;
    File entry = dir.openNextFile();
    while (entry) {
        if (suffix == nullptr || endsWith(baseName(entry.name()), suffix)) {
            count++;
        }
        entry.close();
        entry = dir.openNextFile();
    }
    dir.close();
    return count;
}

uint16_t LittleFsBuffer::pendingCount() {
    return countFiles(PENDING_DIR, nullptr);
}

uint16_t LittleFsBuffer::quarantineCount() {
    return countFiles(QUARANTINE_DIR, kJsonExt);
}
