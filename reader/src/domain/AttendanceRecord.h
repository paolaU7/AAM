#ifndef ATTENDANCERECORD_H
#define ATTENDANCERECORD_H

#include <stdint.h>
#include <string>

struct AttendanceRecord {
    std::string recordId;
    std::string tagUid;
    std::string dni;
    std::string deviceId;
    // Hora UTC de la lectura (ISO 8601). Vacía si el reloj todavía no estaba
    // sincronizado: en ese caso la hora se reconstruye con bootId/uptimeMs
    // cuando NTP sincroniza, o el registro va a cuarentena si el lector se
    // reinició antes (plan-correccion-falacias 1.c). Nunca se reemplaza por la
    // hora de sincronización.
    std::string recordedAt;
    // Arranque del lector en que se hizo la lectura y millis() en ese momento.
    // Solo tienen sentido juntos y dentro del mismo arranque.
    uint32_t bootId = 0;
    uint32_t uptimeMs = 0;
    // true si recordedAt se reconstruyó a partir de uptimeMs (trazabilidad:
    // queda en el buffer y en la cuarentena, no viaja al backend).
    bool timeReconstructed = false;
};

#endif // ATTENDANCERECORD_H
