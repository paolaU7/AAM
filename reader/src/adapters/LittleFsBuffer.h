#ifndef LITTLEFSBUFFER_H
#define LITTLEFSBUFFER_H

#include "OfflineBuffer.h"

/**
 * @brief Implementación concreta de OfflineBuffer usando LittleFS.
 *
 * Almacena cada AttendanceRecord como un archivo JSON individual en el
 * directorio /pending/ de la partición flash del ESP32.
 *
 * Estrategia de almacenamiento:
 * - Un archivo por registro: /pending/{recordId}.json
 * - Se escribe primero /pending/{recordId}.tmp y después se renombra: el
 *   rename de LittleFS es atómico, así que un corte de energía no deja un
 *   JSON a medias. Un .tmp que sobrevive a un reinicio es una escritura
 *   interrumpida y va a cuarentena.
 * - listPending() devuelve identificadores (el orden no está garantizado,
 *   pero todos se enviarán eventualmente).
 * - deleteRecord() elimina el archivo tras sincronización exitosa.
 * - quarantineRecord() mueve el archivo intacto a /quarantine/{recordId}.json
 *   y deja al lado /quarantine/{recordId}.why con el código y el motivo.
 *
 * LittleFS soporta ~1.5 MB en la partición por defecto del ESP32,
 * suficiente para miles de registros (~200 bytes c/u).
 */
class LittleFsBuffer : public OfflineBuffer {
public:
    /**
     * @brief Monta el filesystem LittleFS. Formatea si es la primera vez.
     * Debe llamarse una vez en setup().
     * @return true si el montaje fue exitoso.
     */
    bool begin();

    bool saveRecord(const AttendanceRecord& record) override;
    bool hasPendingRecords() override;
    size_t listPending(std::vector<std::string>& outIds, size_t maxIds) override;
    bool loadRecord(const std::string& recordId, AttendanceRecord& outRecord) override;
    bool deleteRecord(const std::string& recordId) override;
    bool quarantineRecord(const std::string& recordId, int httpCode, const std::string& reason) override;

    /**
     * @brief Retorna la cantidad de registros pendientes (para diagnóstico).
     */
    uint16_t pendingCount();

    /**
     * @brief Cantidad de registros en cuarentena (para diagnóstico).
     */
    uint16_t quarantineCount();

    /// Tope de registros en cuarentena. Con la partición llena se dejaría de
    /// poder guardar asistencia nueva, que es peor que dejar de poner en
    /// cuarentena: al llegar al tope el registro queda pendiente y se avisa.
    static constexpr uint16_t MAX_QUARANTINE = 500;

private:
    static constexpr char PENDING_DIR[] = "/pending";
    static constexpr char QUARANTINE_DIR[] = "/quarantine";

    /**
     * @brief Construye la ruta completa del archivo para un recordId.
     */
    std::string filePath(const std::string& recordId) const;

    /// Mueve /pending/{fileName} a cuarentena con su motivo.
    bool moveToQuarantine(const std::string& fileName, const std::string& recordId,
                          int httpCode, const std::string& reason);

    static uint16_t countFiles(const char* dir, const char* suffix);
};

#endif // LITTLEFSBUFFER_H
