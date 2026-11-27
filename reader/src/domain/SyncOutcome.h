#ifndef SYNCOUTCOME_H
#define SYNCOUTCOME_H

/**
 * @brief Qué hacer con un registro según la respuesta del backend.
 *
 * Antes el flush solo distinguía éxito/fracaso y cortaba ante cualquier
 * fracaso: un registro rechazado definitivamente (p. ej. 422, tarjeta sin
 * alumno) quedaba al frente de la cola y bloqueaba todos los posteriores
 * (plan-correccion-falacias 1.b). La tabla es la de docs/contrato_lector.md §4.
 */
enum class SyncOutcome {
    Accepted,    ///< 200/201/409: el backend ya lo tiene. Se borra del buffer.
    RetryLater,  ///< Red caída, 401/403, 408, 429, 5xx: el registro es válido; se reintenta.
    Rejected     ///< Otros 4xx: el backend no lo va a aceptar nunca. Va a cuarentena.
};

/**
 * @param httpCode Código HTTP, o <= 0 si no hubo respuesta (sin WiFi,
 *                 timeout, conexión rechazada).
 */
inline SyncOutcome classifySyncResult(int httpCode) {
    if (httpCode == 200 || httpCode == 201 || httpCode == 409) {
        return SyncOutcome::Accepted;
    }
    if (httpCode <= 0) {
        return SyncOutcome::RetryLater;
    }
    // 401/403: clave inválida o revocada. No es culpa del registro: descartarlo
    // por un problema de configuración del lector perdería asistencia.
    if (httpCode == 401 || httpCode == 403 || httpCode == 408 || httpCode == 429) {
        return SyncOutcome::RetryLater;
    }
    if (httpCode >= 400 && httpCode < 500) {
        return SyncOutcome::Rejected;
    }
    return SyncOutcome::RetryLater;
}

#endif // SYNCOUTCOME_H
