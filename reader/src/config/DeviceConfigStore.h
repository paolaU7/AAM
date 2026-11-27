#ifndef DEVICECONFIGSTORE_H
#define DEVICECONFIGSTORE_H

#include "DeviceConfig.h"

/**
 * @brief Persistencia de la configuracion del lector en NVS.
 *
 * Antes el deviceId, la API key y el endpoint estaban escritos en main.cpp:
 * reapuntar el lector a otro backend, o darle una clave propia, exigia
 * recompilar y reflashear (plan-correccion-falacias 4.b y 5.b).
 *
 * Los valores viven en el namespace NVS "aam-cfg". Si no hay nada guardado se
 * usan los definidos en tiempo de compilacion (AAM_DEFAULT_BASE_URL), que
 * sirven para el banco de pruebas y nunca contienen un secreto real.
 */
namespace DeviceConfigStore {

/// Carga la configuracion persistida sobre `out`. Devuelve false si todavia
/// no hay una configuracion completa (falta base o clave).
bool load(DeviceConfig& out);

/// Guarda baseUrl y apiKey en NVS. Devuelve false si no pudo escribir.
bool save(const DeviceConfig& cfg);

/// Normaliza una base: recorta espacios y la barra final, y antepone
/// "http://" si no trae esquema. Devuelve "" si no queda nada utilizable.
std::string normalizeBaseUrl(const std::string& raw);

/// Borra la configuracion guardada (para reaprovisionar el lector).
void clear();

} // namespace DeviceConfigStore

#endif // DEVICECONFIGSTORE_H
