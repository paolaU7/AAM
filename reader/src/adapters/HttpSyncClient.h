#ifndef HTTPSYNCCLIENT_H
#define HTTPSYNCCLIENT_H

#include "../domain/AttendanceRecord.h"
#include "../config/DeviceConfig.h"
#include <string>

struct SyncResponse {
    bool success = false;
    bool stored = false;
    bool alreadyRegistered = false;
    std::string studentName;
    std::string status;
    int httpCode = 0;

    explicit operator bool() const { return success; }
};

class HttpSyncClient {
public:
    virtual ~HttpSyncClient() = default;

    /**
     * Sincroniza un registro de asistencia con el backend.
     * Envía POST request incluyendo headers de autenticación.
     * Acepta HTTP 201 (Created), 200 (OK) y 409 como éxito. Para decidir qué
     * hacer con un fracaso, usar classifySyncResult(response.httpCode).
     * @param record El registro a enviar.
     * @param config Configuración del dispositivo (para endpoint y apiKey).
     * @return SyncResponse con los datos parseados del servidor.
     */
    virtual SyncResponse syncRecord(const AttendanceRecord& record, const DeviceConfig& config) = 0;
};

#endif // HTTPSYNCCLIENT_H
