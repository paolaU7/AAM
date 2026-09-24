#include "ConfigPortal.h"

#include <Arduino.h>
#include <WiFiManager.h>

#include "../config/DeviceConfigStore.h"

namespace {

constexpr int kUrlMaxLen = 128;
constexpr int kKeyMaxLen = 128;
constexpr int kIdMaxLen = 48;
constexpr int kConnectTimeoutS = 30;
constexpr int kPortalTimeoutS = 180;

/// Aplica lo cargado en el portal. Un campo vacio conserva el valor anterior:
/// asi se puede cambiar solo la URL sin volver a tipear la API key.
void applyPortalValues(DeviceConfig& cfg,
                       const WiFiManagerParameter& url,
                       const WiFiManagerParameter& key,
                       const WiFiManagerParameter& id) {
    DeviceConfig next = cfg;

    const std::string newUrl = DeviceConfigStore::normalizeBaseUrl(url.getValue());
    if (!newUrl.empty()) {
        next.baseUrl = newUrl;
    }
    const std::string newKey = key.getValue();
    if (!newKey.empty()) {
        next.apiKey = newKey;
    }
    const std::string newId = id.getValue();
    if (!newId.empty()) {
        next.deviceId = newId;
    }

    // Se relee desde NVS para que cfg quede exactamente como se persistio
    // (URL normalizada, espacios recortados).
    if (DeviceConfigStore::save(next)) {
        DeviceConfigStore::load(cfg);
    }
}

} // namespace

bool ConfigPortal::connect(DeviceConfig& cfg, IDisplay& display, bool forcePortal) {
    WiFiManager wm;
    wm.setConnectTimeout(kConnectTimeoutS);
    wm.setConfigPortalTimeout(kPortalTimeoutS);
    wm.setTitle("AAM - Lector de asistencia");

    // La URL y el nombre se precargan con lo actual. La API key nunca se
    // muestra: el campo es de tipo password y vacio significa "mantener".
    WiFiManagerParameter url("aam_url", "URL del backend (con puerto, ej. http://192.168.1.50:8000)",
                             cfg.baseUrl.c_str(), kUrlMaxLen,
                             "placeholder='http://192.168.1.50:8000'");
    WiFiManagerParameter key("aam_key",
                             cfg.apiKey.empty() ? "API key del lector"
                                                : "API key del lector (vacio = mantener la actual)",
                             "", kKeyMaxLen, "type='password' autocomplete='off'");
    WiFiManagerParameter id("aam_id", "Nombre del lector", cfg.deviceId.c_str(), kIdMaxLen);
    wm.addParameter(&url);
    wm.addParameter(&key);
    wm.addParameter(&id);

    // Se dispara al enviar el formulario (pagina WiFi o pagina de parametros),
    // antes de intentar conectar: los datos quedan guardados aunque el WiFi falle.
    wm.setSaveParamsCallback([&]() { applyPortalValues(cfg, url, key, id); });

    const bool openNow = forcePortal || !cfg.isComplete();
    if (openNow) {
        Serial.printf("[Portal] Abierto: conectarse a la red \"%s\" y entrar a http://192.168.4.1 (%d s).\n",
                      ConfigPortal::kApName, kPortalTimeoutS);
        display.showError("Configurar lector", "WiFi: AAM-Setup");
        return wm.startConfigPortal(ConfigPortal::kApName);
    }

    // autoConnect abre el mismo portal si no logra conectarse a la red guardada
    // (por ejemplo, al llevar el lector a otra red).
    return wm.autoConnect(ConfigPortal::kApName);
}
