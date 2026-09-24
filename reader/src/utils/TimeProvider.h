#ifndef TIMEPROVIDER_H
#define TIMEPROVIDER_H

#include <stdint.h>
#include <string>

/**
 * @brief Proveedor de tiempo sincronizado vía NTP.
 *
 * Responsabilidad única: ofrecer la hora actual en UTC como string ISO 8601.
 * La conversión a zona horaria local es responsabilidad de las capas de
 * presentación (frontend o queries del backend), no del firmware.
 *
 * El cliente SNTP del ESP32 sigue intentando en segundo plano después de
 * begin(): si al arrancar no hay red, el reloj se sincroniza solo cuando la
 * red vuelve, y isSynced() lo detecta. Por eso un fallo de NTP ya no reinicia
 * el lector (plan-correccion-falacias 1.c).
 */
class TimeProvider {
public:
    /// Primer instante que se considera una hora real (01/01/2024 UTC), el
    /// mismo límite que aplica el backend (domain.ReadingEpoch). Antes de
    /// sincronizar, el reloj del ESP32 arranca en 1970.
    static constexpr int64_t kMinValidEpochSec = 1704067200LL;

    /**
     * @brief Arranca el cliente SNTP en segundo plano. No bloquea.
     * Debe llamarse en setup() aunque no haya WiFi todavía.
     */
    static void begin();

    /**
     * @brief Arranca SNTP y espera hasta obtener hora válida o agotar el timeout.
     *
     * @param timeoutMs Tiempo máximo de espera en ms (default: 10 000 ms).
     * @return true  si la sincronización fue exitosa.
     * @return false si se agotó el timeout (SNTP sigue intentando en segundo plano).
     */
    static bool syncNtp(uint32_t timeoutMs = 10000);

    /**
     * @brief Retorna la hora actual en formato ISO 8601 / RFC 3339 (UTC estricto).
     *
     * Ejemplo de retorno: "2026-09-10T16:05:23Z"
     *
     * @return std::string con timestamp UTC, o cadena vacía si el reloj
     *         aún no fue sincronizado.
     */
    static std::string nowIso8601Utc();

    /**
     * @brief Epoch actual en ms. Sin sincronizar es el tiempo desde 1970 que
     * cuenta el reloj interno (≈ tiempo desde el arranque): sirve para la parte
     * temporal del ULID, que no se usa como hora de la lectura.
     */
    static uint64_t nowEpochMs();

    /**
     * @brief Hora UTC de una lectura hecha antes de sincronizar el reloj, en
     * este mismo arranque, a partir del millis() de ese momento.
     *
     * @return ISO 8601 UTC, o cadena vacía si el reloj sigue sin sincronizar.
     */
    static std::string reconstructIso8601Utc(uint32_t uptimeMsAtRead);

    /**
     * @brief Indica si el reloj ya tiene una hora real (por syncNtp() o por
     * el SNTP en segundo plano).
     */
    static bool isSynced();

    /**
     * @brief Epoch en ms de un instante pasado del mismo arranque.
     *
     * millis() es monótono dentro de un arranque, así que el instante de la
     * lectura es "ahora" menos lo transcurrido desde entonces. La resta en
     * uint32_t sigue siendo correcta tras el desborde de millis() (~49 días).
     */
    static int64_t reconstructEpochMs(int64_t nowEpochMs, uint32_t nowUptimeMs, uint32_t readUptimeMs) {
        const uint32_t elapsedMs = nowUptimeMs - readUptimeMs;
        return nowEpochMs - static_cast<int64_t>(elapsedMs);
    }

    /// Formatea un epoch en segundos como "AAAA-MM-DDTHH:MM:SSZ".
    static std::string formatIso8601Utc(int64_t epochSec);
};

#endif // TIMEPROVIDER_H
