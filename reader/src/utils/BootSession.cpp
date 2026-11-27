#include "BootSession.h"

#include <Arduino.h>
#include <Preferences.h>

namespace {

constexpr char kNamespace[] = "aam-boot";
constexpr char kKeyCount[] = "count";

uint32_t currentId = 0;

} // namespace

uint32_t BootSession::begin() {
    Preferences prefs;
    if (!prefs.begin(kNamespace, false)) {
        Serial.println("[Boot] No se pudo abrir NVS: arranque sin identificador.");
        currentId = 0;
        return currentId;
    }
    uint32_t next = prefs.getUInt(kKeyCount, 0) + 1;
    if (next == 0) {
        next = 1;  // 0 queda reservado para "sin identificador"
    }
    if (prefs.putUInt(kKeyCount, next) == 0) {
        Serial.println("[Boot] No se pudo guardar el contador de arranques.");
        next = 0;
    }
    prefs.end();
    currentId = next;
    Serial.printf("[Boot] Arranque #%lu\n", static_cast<unsigned long>(currentId));
    return currentId;
}

uint32_t BootSession::id() {
    return currentId;
}
