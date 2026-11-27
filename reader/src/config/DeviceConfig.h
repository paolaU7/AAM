#ifndef DEVICECONFIG_H
#define DEVICECONFIG_H

#include <string>

/**
 * @brief Configuración del dispositivo, persistida en NVS.
 *
 * Las credenciales WiFi NO se almacenan aquí: WiFiManager las persiste
 * internamente en el NVS (Non-Volatile Storage) del ESP32.
 *
 * `baseUrl` reemplaza al endpoint fijo anterior. Debe incluir esquema, host
 * y puerto (ej. "http://192.168.1.50:8000"): el backend escucha en 8000 y una
 * URL sin puerto se resolvia al 80, de modo que las lecturas nunca llegaban
 * (plan-correccion-falacias 5.b).
 */
struct DeviceConfig {
    std::string deviceId;   ///< Nombre del lector, solo para diagnostico. La identidad real la da la API key.
    std::string apiKey;     ///< Clave de autorizacion para el backend. Se persiste en NVS, no va en el codigo.
    std::string baseUrl;    ///< Base del backend con esquema, host y puerto. Sin barra final.

    /// Endpoints derivados de baseUrl. Antes el de estado se obtenia
    /// reemplazando "/attendance" por "/status" dentro de la URL, lo que se
    /// rompia si la ruta cambiaba.
    std::string attendanceEndpoint() const { return baseUrl + "/device/attendance"; }
    std::string syncEndpoint() const { return baseUrl + "/device/sync"; }
    std::string statusEndpoint() const { return baseUrl + "/device/status"; }
    std::string healthEndpoint() const { return baseUrl + "/device/health"; }

    /// Hay configuracion suficiente para hablar con el backend.
    bool isComplete() const { return !baseUrl.empty() && !apiKey.empty(); }
};

#endif // DEVICECONFIG_H
