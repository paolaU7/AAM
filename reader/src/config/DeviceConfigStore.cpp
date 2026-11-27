#include "DeviceConfigStore.h"

#include <Arduino.h>
#include <Preferences.h>

namespace {

constexpr char kNamespace[] = "aam-cfg";
constexpr char kKeyBaseUrl[] = "base_url";
constexpr char kKeyApiKey[] = "api_key";
constexpr char kKeyDeviceId[] = "device_id";

// Valores de compilacion. Se definen con -D en platformio.ini para el banco
// de pruebas; nunca deben contener un secreto real porque quedan en el
// binario y en el repositorio.
#ifndef AAM_DEFAULT_BASE_URL
#define AAM_DEFAULT_BASE_URL ""
#endif
#ifndef AAM_DEFAULT_DEVICE_ID
#define AAM_DEFAULT_DEVICE_ID "lector-sin-nombre"
#endif

std::string trim(const std::string& s) {
    const char* ws = " \t\r\n";
    const size_t first = s.find_first_not_of(ws);
    if (first == std::string::npos) {
        return "";
    }
    const size_t last = s.find_last_not_of(ws);
    return s.substr(first, last - first + 1);
}

} // namespace

std::string DeviceConfigStore::normalizeBaseUrl(const std::string& raw) {
    std::string url = trim(raw);
    if (url.empty()) {
        return "";
    }
    // Si viene con esquema duplicado o barra simple (ej: "http:/", "http://http:/")
    // se limpia el prefijo para normalizarlo limpiamente.
    while (url.rfind("http://", 0) == 0 || url.rfind("http:/", 0) == 0 || url.rfind("http:", 0) == 0) {
        if (url.rfind("http://", 0) == 0) url = url.substr(7);
        else if (url.rfind("http:/", 0) == 0) url = url.substr(6);
        else if (url.rfind("http:", 0) == 0) url = url.substr(5);
    }
    while (url.rfind("https://", 0) == 0 || url.rfind("https:/", 0) == 0 || url.rfind("https:", 0) == 0) {
        if (url.rfind("https://", 0) == 0) url = url.substr(8);
        else if (url.rfind("https:/", 0) == 0) url = url.substr(7);
        else if (url.rfind("https:", 0) == 0) url = url.substr(6);
    }
    url = trim(url);
    if (url.empty()) {
        return "";
    }
    url = "http://" + url;
    while (!url.empty() && url.back() == '/') {
        url.pop_back();
    }
    if (url == "http://" || url == "http:/" || url == "http:") {
        return "";
    }
    return url;
}

bool DeviceConfigStore::load(DeviceConfig& out) {
    Preferences prefs;
    if (!prefs.begin(kNamespace, /*readOnly=*/true)) {
        // Primer arranque: todavia no existe el namespace.
        out.baseUrl = normalizeBaseUrl(AAM_DEFAULT_BASE_URL);
        out.deviceId = AAM_DEFAULT_DEVICE_ID;
        out.apiKey = "";
        return out.isComplete();
    }

    out.baseUrl = normalizeBaseUrl(prefs.getString(kKeyBaseUrl, AAM_DEFAULT_BASE_URL).c_str());
    out.apiKey = trim(prefs.getString(kKeyApiKey, "").c_str());
    out.deviceId = trim(prefs.getString(kKeyDeviceId, AAM_DEFAULT_DEVICE_ID).c_str());
    prefs.end();

    return out.isComplete();
}

bool DeviceConfigStore::save(const DeviceConfig& cfg) {
    Preferences prefs;
    if (!prefs.begin(kNamespace, /*readOnly=*/false)) {
        Serial.println("[Config] No se pudo abrir NVS para escritura.");
        return false;
    }
    // Los valores pueden venir del portal web, donde es facil pegar espacios.
    const std::string base = normalizeBaseUrl(cfg.baseUrl);
    const std::string apiKey = trim(cfg.apiKey);
    const std::string deviceId = trim(cfg.deviceId);
    prefs.putString(kKeyBaseUrl, base.c_str());
    prefs.putString(kKeyApiKey, apiKey.c_str());
    prefs.putString(kKeyDeviceId, deviceId.c_str());
    prefs.end();
    // No se registra la clave: solo se confirma que quedo guardada.
    Serial.printf("[Config] Guardada. Backend: %s | lector: %s | clave: %s\n",
                  base.c_str(), deviceId.c_str(), apiKey.empty() ? "ausente" : "presente");
    return true;
}

void DeviceConfigStore::clear() {
    Preferences prefs;
    if (prefs.begin(kNamespace, /*readOnly=*/false)) {
        prefs.clear();
        prefs.end();
        Serial.println("[Config] Configuracion borrada.");
    }
}
