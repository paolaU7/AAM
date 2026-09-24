#include "TimeProvider.h"

#include <Arduino.h>
#include <sys/time.h>
#include <time.h>

// ---------------------------------------------------------------------------
// Servidores NTP — pool global + respaldo de Google
// ---------------------------------------------------------------------------
static constexpr char NTP_SERVER_1[] = "pool.ntp.org";
static constexpr char NTP_SERVER_2[] = "time.google.com";

// GMT offset = 0 (siempre UTC). Ajuste de horario de verano = 0.
// La conversión a zona local corresponde al frontend / backend, no al firmware.
static constexpr long  GMT_OFFSET_SEC  = 0;
static constexpr int   DAYLIGHT_OFFSET = 0;

// Definición out-of-line requerida por C++14 (GCC 8.4 Xtensa)
constexpr int64_t TimeProvider::kMinValidEpochSec;

// Estado interno: indica si ya se obtuvo una sincronización válida.
static bool _synced = false;

// ---------------------------------------------------------------------------

void TimeProvider::begin() {
    configTime(GMT_OFFSET_SEC, DAYLIGHT_OFFSET, NTP_SERVER_1, NTP_SERVER_2);
}

bool TimeProvider::syncNtp(uint32_t timeoutMs) {
    begin();

    Serial.print("[TimeProvider] Esperando sincronización NTP");

    const uint32_t start = millis();
    while (millis() - start < timeoutMs) {
        if (isSynced()) {
            Serial.println(" OK");
            return true;
        }
        Serial.print(".");
        delay(500);
    }

    Serial.println(" TIMEOUT (SNTP sigue intentando en segundo plano)");
    return false;
}

bool TimeProvider::isSynced() {
    // Una vez que el reloj tuvo hora real no vuelve a 1970, así que basta con
    // detectarlo una vez. No se usa getLocalTime(): sin hora válida bloquea
    // hasta 5 s esperando, lo que congelaba el loop en cada lectura.
    if (!_synced && static_cast<int64_t>(time(nullptr)) >= kMinValidEpochSec) {
        _synced = true;
        Serial.println("[TimeProvider] Reloj sincronizado.");
    }
    return _synced;
}

std::string TimeProvider::formatIso8601Utc(int64_t epochSec) {
    const time_t t = static_cast<time_t>(epochSec);
    struct tm timeinfo;
    gmtime_r(&t, &timeinfo);

    // Formato: "2026-09-10T16:05:23Z"  (20 chars + null terminator)
    char buf[32];
    snprintf(buf, sizeof(buf),
             "%04d-%02d-%02dT%02d:%02d:%02dZ",
             timeinfo.tm_year + 1900,
             timeinfo.tm_mon  + 1,
             timeinfo.tm_mday,
             timeinfo.tm_hour,
             timeinfo.tm_min,
             timeinfo.tm_sec);

    return std::string(buf);
}

std::string TimeProvider::nowIso8601Utc() {
    if (!isSynced()) {
        return "";
    }
    return formatIso8601Utc(static_cast<int64_t>(time(nullptr)));
}

uint64_t TimeProvider::nowEpochMs() {
    struct timeval tv;
    gettimeofday(&tv, nullptr);
    return static_cast<uint64_t>(tv.tv_sec) * 1000ULL + static_cast<uint64_t>(tv.tv_usec / 1000);
}

std::string TimeProvider::reconstructIso8601Utc(uint32_t uptimeMsAtRead) {
    if (!isSynced()) {
        return "";
    }
    const int64_t readEpochMs = reconstructEpochMs(
        static_cast<int64_t>(nowEpochMs()), millis(), uptimeMsAtRead);
    return formatIso8601Utc(readEpochMs / 1000);
}
