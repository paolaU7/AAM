#ifndef OFFLINEBUFFER_H
#define OFFLINEBUFFER_H

#include "../domain/AttendanceRecord.h"
#include <string>
#include <vector>

class OfflineBuffer {
public:
    virtual ~OfflineBuffer() = default;

    /**
     * Guarda (o reemplaza) un registro en el almacenamiento persistente.
     * La escritura es atómica: un corte de energía deja el registro anterior
     * o el nuevo, nunca un archivo a medias.
     * @param record El registro de asistencia.
     * @return true si se guardó correctamente.
     */
    virtual bool saveRecord(const AttendanceRecord& record) = 0;

    /**
     * @return true si hay al menos un registro sin sincronizar.
     */
    virtual bool hasPendingRecords() = 0;

    /**
     * Lista hasta `maxIds` identificadores pendientes, sin leerlos.
     * Reemplaza a getNextRecord(): devolver siempre "el primero" hacía que un
     * archivo ilegible o un registro rechazado bloqueara toda la cola
     * (plan-correccion-falacias 1.b).
     * @return cantidad de identificadores agregados a outIds.
     */
    virtual size_t listPending(std::vector<std::string>& outIds, size_t maxIds) = 0;

    /**
     * Lee un registro pendiente.
     * @return false si no existe o no se puede interpretar (el llamador debe
     *         mandarlo a cuarentena: no hay forma de reenviarlo).
     */
    virtual bool loadRecord(const std::string& recordId, AttendanceRecord& outRecord) = 0;

    /**
     * Elimina un registro del almacenamiento por su ID.
     * Usado después de que un registro fue enviado exitosamente al backend.
     * @param recordId El identificador único del registro.
     * @return true si se eliminó correctamente.
     */
    virtual bool deleteRecord(const std::string& recordId) = 0;

    /**
     * Saca un registro de la cola sin borrarlo: lo mueve a cuarentena junto
     * con el motivo, para que se pueda investigar o recuperar a mano.
     * @param httpCode Código del backend, o 0 si el rechazo es local.
     * @return false si no se pudo mover (el registro sigue pendiente).
     */
    virtual bool quarantineRecord(const std::string& recordId, int httpCode, const std::string& reason) = 0;
};

#endif // OFFLINEBUFFER_H
