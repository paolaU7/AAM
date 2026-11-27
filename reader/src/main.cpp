#include <Arduino.h>
#include <Wire.h>
#include <WiFiManager.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <vector>

#include "config/DeviceConfig.h"
#include "config/DeviceConfigStore.h"
#include "domain/AttendanceRecord.h"
#include "domain/SyncOutcome.h"
#include "adapters/NfcReader.h"
#include "adapters/MatrixKeypad3x4.h"
#include "adapters/SerialKeypad.h"
#include "adapters/CompositeKeypad.h"
#include "adapters/DniInputHandler.h"
#include "adapters/EspHttpSyncClient.h"
#include "adapters/LittleFsBuffer.h"
#include "adapters/SerialDisplay.h"
#include "adapters/ConfigPortal.h"
#include "utils/UlidGenerator.h"
#include "utils/TimeProvider.h"
#include "utils/LogMask.h"
#include "utils/BootSession.h"

// ---------------------------------------------------------------------------
// Modos de Operación del Firmware
// ---------------------------------------------------------------------------
enum DeviceMode {
    MODE_ATTENDANCE,
    MODE_PAIRING
};

// ---------------------------------------------------------------------------
// Variables globales (orquestación)
// ---------------------------------------------------------------------------
DeviceConfig       deviceConfig;
NfcReader          nfcReader;
MatrixKeypad3x4    matrixKeypad;
SerialKeypad       serialKeypad;
CompositeKeypad    compositeKeypad(&matrixKeypad, &serialKeypad);
DniInputHandler    dniHandler(&compositeKeypad);
EspHttpSyncClient  httpClient;
LittleFsBuffer     offlineBuffer;
SerialDisplay      display;

DeviceMode         currentMode = MODE_ATTENDANCE;

// Pin del LED integrado en el ESP32 (NodeMCU-32S usa el 2)
static constexpr int LED_PIN = 2;

// Pines para LEDs externos de estado en el totem fisico
static constexpr int LED_GREEN_PIN = 4;   // Verde: Asistencia confirmada / Presente / Teclado OK
static constexpr int LED_RED_PIN   = 19;  // Rojo: Rechazado / Error / No registrado / Borrado

// Botón BOOT de la placa (GPIO 0). Mantenerlo apretado con el lector ya
// funcionando reabre el portal "AAM-Setup" para cambiar red, URL o API key.
// No apretarlo al enchufar: con GPIO 0 en bajo el ESP32 entra en modo de
// programación y el firmware no arranca.
static constexpr int CONFIG_BUTTON_PIN = 0;
static constexpr uint32_t CONFIG_HOLD_MS = 3000;

// Intervalo de flush de registros pendientes (ms) y polling de estado
static constexpr uint32_t FLUSH_INTERVAL_MS       = 30000;
static constexpr uint32_t STATUS_POLL_INTERVAL_MS = 5000;
static constexpr uint32_t NFC_POLL_INTERVAL_MS    = 120;
static constexpr uint32_t NFC_DEBOUNCE_MS         = 1500;
static constexpr uint32_t DNI_DEBOUNCE_MS         = 1000;
static constexpr uint32_t WIFI_RETRY_INTERVAL_MS  = 60000;

// Por cada flush se revisan hasta FLUSH_SCAN_MAX pendientes y se envían hasta
// FLUSH_MAX_SENDS. Revisar más de los que se envían permite saltear los que
// esperan hora sin frenar al resto.
static constexpr size_t  FLUSH_SCAN_MAX  = 32;
static constexpr uint8_t FLUSH_MAX_SENDS = 10;

static uint32_t lastFlushAttempt = 0;
static uint32_t lastWifiRetry    = 0;
static uint32_t lastStatusPoll   = 0;
static uint32_t lastNfcPollTime  = 0;
static uint32_t lastNfcReadTime  = 0;
static uint32_t lastDniReadTime  = 0;
static uint32_t configPressStart = 0;

void indicateSuccess() {
    digitalWrite(LED_GREEN_PIN, HIGH);
    digitalWrite(LED_PIN, HIGH);
    delay(400);
    digitalWrite(LED_GREEN_PIN, LOW);
    digitalWrite(LED_PIN, LOW);
}

void indicateAlreadyRegistered() {
    for (int i = 0; i < 2; i++) {
        digitalWrite(LED_GREEN_PIN, HIGH);
        digitalWrite(LED_PIN, HIGH);
        delay(150);
        digitalWrite(LED_GREEN_PIN, LOW);
        digitalWrite(LED_PIN, LOW);
        if (i == 0) delay(100);
    }
}

void indicateError() {
    for (int i = 0; i < 3; i++) {
        digitalWrite(LED_RED_PIN, HIGH);
        digitalWrite(LED_PIN, HIGH);
        delay(150);
        digitalWrite(LED_RED_PIN, LOW);
        digitalWrite(LED_PIN, LOW);
        if (i < 2) delay(100);
    }
}

void indicateKeypress(char key) {
    if (key == '*') {
        digitalWrite(LED_RED_PIN, HIGH);
        delay(35);
        digitalWrite(LED_RED_PIN, LOW);
    } else {
        digitalWrite(LED_GREEN_PIN, HIGH);
        delay(35);
        digitalWrite(LED_GREEN_PIN, LOW);
    }
}

void blinkLed(int times) {
    if (times <= 1) {
        indicateSuccess();
    } else {
        indicateError();
    }
}

/// Sin red el lector no se reinicia (plan-correccion-falacias 1.c): sigue
/// offline y reintenta con las credenciales guardadas (ver loop).
void startOfflineWifi() {
    Serial.println("[WiFi] Sin conexion. Se continua en modo offline y se reintentara.");
    display.showError("Sin WiFi", "Modo offline");
    WiFi.mode(WIFI_STA);
    WiFi.setAutoReconnect(true);
    WiFi.begin();
}

/**
 * @brief Reabre el portal si se mantiene BOOT apretado CONFIG_HOLD_MS.
 *
 * Pensado para cambiar de red o de servidor (p. ej. de casa a la escuela)
 * sin reflashear. El portal bloquea hasta guardar o vencer su timeout.
 */
void checkConfigButton() {
    if (digitalRead(CONFIG_BUTTON_PIN) != LOW) {
        configPressStart = 0;
        return;
    }
    if (configPressStart == 0) {
        configPressStart = millis();
        return;
    }
    if ((uint32_t)(millis() - configPressStart) < CONFIG_HOLD_MS) {
        return;
    }
    configPressStart = 0;
    Serial.println("[Config] BOOT mantenido: abriendo portal de configuracion.");
    if (ConfigPortal::connect(deviceConfig, display, /*forcePortal=*/true)) {
        Serial.printf("[WiFi] Conectado. IP: %s\n", WiFi.localIP().toString().c_str());
    } else {
        startOfflineWifi();
    }
    display.showIdle();
}

/**
 * @brief Consulta periódica al backend para sincronizar el modo de operación.
 */
void pollDeviceStatus() {
    if (WiFi.status() != WL_CONNECTED) {
        return;
    }

    if (!deviceConfig.isComplete()) {
        return;
    }

    HTTPClient http;
    // La URL de estado se deriva de la base configurada. Antes se obtenia
    // reemplazando "/attendance" dentro del endpoint, con una URL fija como
    // respaldo (plan-correccion-falacias 5.b).
    const std::string url = deviceConfig.statusEndpoint();

    if (!http.begin(url.c_str())) {
        return;
    }

    http.addHeader("X-API-Key", deviceConfig.apiKey.c_str());
    std::string authHeader = "Bearer " + deviceConfig.apiKey;
    http.addHeader("Authorization", authHeader.c_str());

    int httpCode = http.GET();
    if (httpCode == 200) {
        String payload = http.getString();
        JsonDocument doc;
        DeserializationError err = deserializeJson(doc, payload);
        if (!err) {
            const char* modeStr = doc["mode"];
            if (modeStr != nullptr) {
                DeviceMode newMode = (strcmp(modeStr, "pairing") == 0) ? MODE_PAIRING : MODE_ATTENDANCE;
                if (newMode != currentMode) {
                    currentMode = newMode;
                    if (currentMode == MODE_PAIRING) {
                        Serial.println("[MODE] Cambiado a MODO VINCULACION (MODE_PAIRING)");
                        display.showPairingIdle();
                    } else {
                        Serial.println("[MODE] Cambiado a MODO ASISTENCIA (MODE_ATTENDANCE)");
                        display.showIdle();
                    }
                }
            }
        }
    }
    http.end();
}

/**
 * @brief Procesa el registro de asistencia generado por NFC o DNI.
 */
bool processAttendanceRecord(const std::string& tagUid, const std::string& dni) {
    // Momento de la lectura según el reloj monótono: permite reconstruir la
    // hora real si NTP todavía no sincronizó.
    const uint32_t readUptimeMs = millis();

    // Obtener timestamp UTC real desde el reloj sincronizado con NTP. Antes,
    // sin hora la lectura se descartaba aunque existiera el buffer offline
    // (plan-correccion-falacias 1.c). Ahora se conserva sin hora: en vivo el
    // backend usa la hora de recepción, y en el buffer la hora se reconstruye
    // al sincronizar (o va a cuarentena si el lector se reinicia antes).
    std::string recordedAt = TimeProvider::nowIso8601Utc();
    if (recordedAt.empty()) {
        Serial.println("[WARN] Reloj sin sincronizar: la hora de esta lectura se reconstruira al sincronizar NTP.");
    }

    // Generar ULID. Sin hora real su parte temporal no es confiable, pero la
    // parte aleatoria (80 bits) mantiene la unicidad, y la hora de la lectura
    // nunca se toma del ULID.
    std::string ulid = UlidGenerator::generateUlid(TimeProvider::nowEpochMs());

    // Ensamblar registro de dominio
    AttendanceRecord record;
    record.recordId   = ulid;
    record.tagUid     = tagUid;
    record.dni        = dni;
    record.deviceId   = deviceConfig.deviceId;
    record.recordedAt = recordedAt;
    record.bootId     = BootSession::id();
    record.uptimeMs   = readUptimeMs;

    // -----------------------------------------------------------------------
    // MODO VINCULACION: Bypass estricto de LittleFS (Regla de Oro)
    // -----------------------------------------------------------------------
    if (currentMode == MODE_PAIRING) {
        Serial.println("[PAIRING] Procesando lectura para vinculacion...");
        if (!tagUid.empty()) {
            display.showPairingRead(tagUid);
        }

        if (WiFi.status() != WL_CONNECTED) {
            Serial.println("[PAIRING] Fallo de red. NUNCA guardar en LittleFS.");
            display.showError("Error de conexion", "Reintente");
            blinkLed(3);
            return false;
        }

        SyncResponse resp = httpClient.syncRecord(record, deviceConfig);
        if (resp.success) {
            Serial.println("[PAIRING] Tarjeta transmitida al panel.");
            if (!resp.studentName.empty()) {
                display.showPairingSuccess(resp.studentName);
            } else {
                display.showPairingRead(tagUid);
            }
            blinkLed(1);
            return true;
        } else {
            Serial.println("[PAIRING] Error comunicando con backend.");
            display.showError("Error servidor", "Reintente");
            blinkLed(3);
            return false;
        }
    }

    // -----------------------------------------------------------------------
    // MODO ASISTENCIA: Enviar o guardar en LittleFS
    // -----------------------------------------------------------------------
    SyncResponse resp = httpClient.syncRecord(record, deviceConfig);
    const SyncOutcome outcome = classifySyncResult(resp.httpCode);
    if (outcome == SyncOutcome::Accepted) {
        Serial.println("[SYNC] Registro procesado exitosamente por backend.");
        if (resp.alreadyRegistered) {
            std::string name = resp.studentName.empty() ? "Alumno" : resp.studentName;
            display.showAlreadyRegistered(name);
            indicateAlreadyRegistered();
            return true;
        } else {
            std::string name = resp.studentName.empty() ? "Alumno" : resp.studentName;
            std::string st = resp.status.empty() ? "PRESENTE" : resp.status;
            display.showSuccess(name, st);
            indicateSuccess();
            return true;
        }
    } else if (outcome == SyncOutcome::Rejected) {
        // El backend no la va a aceptar nunca (p. ej. tarjeta sin alumno):
        // guardarla como pendiente solo la reenviaría para siempre. Se avisa
        // en pantalla y queda en cuarentena para poder investigarla.
        Serial.printf("[SYNC] Lectura rechazada por el backend (HTTP %d).\n", resp.httpCode);
        display.showError("No registrado", (resp.httpCode == 404 || resp.httpCode == 422) ? "Alumno no existe" : "Lectura invalida");
        if (!(offlineBuffer.saveRecord(record) &&
              offlineBuffer.quarantineRecord(record.recordId, resp.httpCode, "rechazada en vivo"))) {
            Serial.println("[SYNC] No se pudo mover a cuarentena la lectura rechazada.");
        }
        blinkLed(3);
        return false;
    } else {
        // Red caída o backend inaccesible → guardar en buffer offline LittleFS
        if (offlineBuffer.saveRecord(record)) {
            Serial.println("[SYNC] Guardado en buffer offline (LittleFS).");
            display.showOfflineSaved();
            blinkLed(1);
            return true;
        } else {
            Serial.println("[SYNC] CRITICO: Fallo al guardar en LittleFS. Registro perdido.");
            display.showError("Error LittleFS", "Registro perdido");
            blinkLed(3);
            return false;
        }
    }
}

/// Situación de la hora de un registro pendiente.
enum class PendingTime {
    Ready,          ///< Tiene hora (propia o recién reconstruida): se puede enviar.
    Wait,           ///< Es de este arranque pero el reloj sigue sin sincronizar.
    Unrecoverable   ///< Es de otro arranque: su uptime ya no permite saber la hora.
};

/**
 * @brief Completa la hora de un registro guardado con el reloj sin sincronizar.
 *
 * Nunca se le pone la hora de sincronización: el backend la registraría como
 * hora de llegada y la asistencia quedaría mal (tarde o en otro turno).
 */
PendingTime resolvePendingTime(AttendanceRecord& record) {
    if (!record.recordedAt.empty()) {
        return PendingTime::Ready;
    }
    if (record.bootId == 0 || record.bootId != BootSession::id()) {
        return PendingTime::Unrecoverable;
    }
    if (!TimeProvider::isSynced()) {
        return PendingTime::Wait;
    }
    record.recordedAt = TimeProvider::reconstructIso8601Utc(record.uptimeMs);
    record.timeReconstructed = true;
    // Se persiste antes de enviar: si el lector se reinicia entre el cálculo
    // y la confirmación del backend, la hora ya no se podría reconstruir.
    if (!offlineBuffer.saveRecord(record)) {
        Serial.printf("[Flush] No se pudo guardar la hora reconstruida de %s.\n",
                      record.recordId.c_str());
    }
    return PendingTime::Ready;
}

/**
 * @brief Envía los registros del buffer offline.
 *
 * Antes se cortaba ante cualquier fracaso, de modo que un registro rechazado
 * definitivamente (o un archivo ilegible) quedaba al frente y bloqueaba toda
 * la cola (plan-correccion-falacias 1.b). Ahora:
 * - aceptado (2xx/409) → se borra;
 * - rechazado (otros 4xx) → cuarentena, y se sigue con el resto;
 * - fallo temporal (red, 401/403, 429, 5xx) → se corta y se reintenta en el
 *   próximo flush, sin perder nada.
 */
void flushPendingRecords() {
    std::vector<std::string> ids;
    offlineBuffer.listPending(ids, FLUSH_SCAN_MAX);

    uint8_t sent = 0;
    uint8_t synced = 0;
    uint8_t quarantined = 0;

    for (const std::string& id : ids) {
        if (sent >= FLUSH_MAX_SENDS) {
            break;
        }

        AttendanceRecord pending;
        if (!offlineBuffer.loadRecord(id, pending)) {
            if (offlineBuffer.quarantineRecord(id, 0, "archivo ilegible")) {
                quarantined++;
            }
            continue;
        }

        switch (resolvePendingTime(pending)) {
            case PendingTime::Wait:
                continue;
            case PendingTime::Unrecoverable:
                if (offlineBuffer.quarantineRecord(id, 0,
                        "sin hora confiable: el lector se reinicio antes de sincronizar el reloj")) {
                    quarantined++;
                }
                continue;
            case PendingTime::Ready:
                break;
        }

        SyncResponse resp = httpClient.syncRecord(pending, deviceConfig);
        sent++;
        const SyncOutcome outcome = classifySyncResult(resp.httpCode);
        if (outcome == SyncOutcome::Accepted) {
            offlineBuffer.deleteRecord(id);
            synced++;
        } else if (outcome == SyncOutcome::Rejected) {
            if (offlineBuffer.quarantineRecord(id, resp.httpCode, "rechazado por el backend")) {
                quarantined++;
            }
        } else {
            Serial.printf("[Flush] Backend no disponible (HTTP %d). Reintentando despues.\n",
                          resp.httpCode);
            break;
        }
    }

    if (synced > 0 || quarantined > 0) {
        Serial.printf("[Flush] %u sincronizados, %u a cuarentena.\n", synced, quarantined);
    }
}

#ifndef PIO_UNIT_TESTING

void setup() {
    Serial.begin(115200);
    while (!Serial) delay(10);

    Serial.println("\n=== AAM Firmware: Inicializando ===");

    pinMode(LED_PIN, OUTPUT);
    digitalWrite(LED_PIN, LOW);
    pinMode(LED_GREEN_PIN, OUTPUT);
    digitalWrite(LED_GREEN_PIN, LOW);
    pinMode(LED_RED_PIN, OUTPUT);
    digitalWrite(LED_RED_PIN, LOW);
    pinMode(CONFIG_BUTTON_PIN, INPUT_PULLUP);

    // Secuencia inicial en LEDs externos (test visual de arranque)
    digitalWrite(LED_GREEN_PIN, HIGH);
    digitalWrite(LED_RED_PIN, HIGH);
    delay(250);
    digitalWrite(LED_GREEN_PIN, LOW);
    digitalWrite(LED_RED_PIN, LOW);

    display.begin();
    dniHandler.setKeyCallback(indicateKeypress);

    // 0. Identificador de este arranque (antes de cualquier lectura).
    BootSession::begin();

    // 1. Configuración del dispositivo desde NVS.
    // Antes estaba escrita en el código: la URL fija apuntaba al puerto 80
    // mientras el backend escucha en 8000, y la clave era la misma para todos
    // los lectores (plan-correccion-falacias 4.b y 5.b).
    if (!DeviceConfigStore::load(deviceConfig)) {
        Serial.println("[Config] Sin configuración completa en NVS.");
        Serial.println("[Config] Falta la URL del backend (con puerto) y/o la API key del lector.");
        Serial.println("[Config] El lector sigue operativo y guarda las lecturas en el buffer offline.");
        display.showError("Falta config", "Ver portal");
    } else {
        Serial.printf("[Config] Backend: %s\n", deviceConfig.baseUrl.c_str());
    }

    // 2. WiFi + aprovisionamiento con el portal "AAM-Setup". Se abre solo si
    // falta la URL o la API key, o si no logra conectarse a la red guardada.
    Serial.println("[WiFi] Iniciando WiFiManager...");
    if (ConfigPortal::connect(deviceConfig, display, /*forcePortal=*/false)) {
        Serial.print("[WiFi] Conectado. IP: ");
        Serial.println(WiFi.localIP());
    } else {
        // Antes se reiniciaba: sin red el lector entraba en un bucle de
        // reinicios y no registraba a nadie, pese a tener buffer offline
        // (plan-correccion-falacias 1.c). Ahora sigue offline y reintenta con
        // las credenciales guardadas (ver loop). El portal se puede reabrir
        // manteniendo BOOT apretado.
        startOfflineWifi();
    }
    if (deviceConfig.isComplete()) {
        Serial.printf("[Config] Backend: %s | lector: %s\n",
                      deviceConfig.baseUrl.c_str(), deviceConfig.deviceId.c_str());
    } else {
        Serial.println("[Config] Sigue sin URL o API key: las lecturas se guardan offline.");
    }

    // 3. NTP. Tampoco se reinicia sin hora: el cliente SNTP sigue en segundo
    // plano y las lecturas se guardan con su uptime hasta que sincronice.
    if (WiFi.status() == WL_CONNECTED) {
        if (!TimeProvider::syncNtp()) {
            Serial.println("[NTP] Sin hora todavia. Las lecturas se conservan con su uptime.");
        }
    } else {
        TimeProvider::begin();
    }

    // 4. Buffer offline (LittleFS)
    if (!offlineBuffer.begin()) {
        Serial.println("[Buffer] Error Fatal al montar LittleFS.");
    }

    // 5. Lector NFC
    if (!nfcReader.begin()) {
        Serial.println("[NFC] Error Fatal: No se detecta el PN532.");
        while (true) delay(1000);
    }

    // 6. Teclado
    dniHandler.begin();

    display.showIdle();
    Serial.println("[Totem] Lector listo.");
}

void loop() {
    // 0. Actualizar timers no bloqueantes de Display
    display.update();

    // 0b. Reconexión WiFi periódica (no bloqueante)
    if (WiFi.status() != WL_CONNECTED &&
        (uint32_t)(millis() - lastWifiRetry) >= WIFI_RETRY_INTERVAL_MS) {
        lastWifiRetry = millis();
        WiFi.reconnect();
    }

    // 0c. BOOT mantenido → portal de configuración
    checkConfigButton();

    // 1. Polling periódico de estado cada 5 segundos
    if ((uint32_t)(millis() - lastStatusPoll) >= STATUS_POLL_INTERVAL_MS) {
        lastStatusPoll = millis();
        pollDeviceStatus();
    }

    // 2. Detección NFC (sondeo espaciado + debounce millis tras lectura)
    const uint32_t nowNfcMs = millis();
    if ((uint32_t)(nowNfcMs - lastNfcReadTime) >= NFC_DEBOUNCE_MS &&
        (uint32_t)(nowNfcMs - lastNfcPollTime) >= NFC_POLL_INTERVAL_MS) {
        lastNfcPollTime = nowNfcMs;
        std::string tagUid;
        if (nfcReader.tryReadTag(tagUid)) {
            lastNfcReadTime = millis();
            Serial.print("\nTarjeta detectada - UID: ");
            Serial.println(maskTail(tagUid).c_str());
            processAttendanceRecord(tagUid, "");
            Serial.println("-----------------------------------");
        }
    }

    // 3. Detección DNI (no bloqueante con debounce millis)
    if ((uint32_t)(millis() - lastDniReadTime) >= DNI_DEBOUNCE_MS) {
        std::string enteredDni;
        if (dniHandler.pollDni(enteredDni)) {
            lastDniReadTime = millis();
            Serial.print("\nDNI ingresado: ");
            Serial.println(maskTail(enteredDni).c_str());
            processAttendanceRecord("", enteredDni);
            Serial.println("-----------------------------------");
        }
    }

    // 4. Flush periódico de registros offline (SOLO en modo asistencia y con
    // backend configurado)
    if (currentMode == MODE_ATTENDANCE &&
        deviceConfig.isComplete() &&
        WiFi.status() == WL_CONNECTED &&
        (uint32_t)(millis() - lastFlushAttempt) >= FLUSH_INTERVAL_MS &&
        offlineBuffer.hasPendingRecords()) {

        lastFlushAttempt = millis();
        Serial.println("[Flush] Intentando enviar registros pendientes...");
        flushPendingRecords();
    }
}

#endif // PIO_UNIT_TESTING