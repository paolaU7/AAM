#ifndef CONFIGPORTAL_H
#define CONFIGPORTAL_H

#include "IDisplay.h"
#include "../config/DeviceConfig.h"

/**
 * @brief Portal cautivo de aprovisionamiento del lector ("AAM-Setup").
 *
 * Ademas de la red WiFi, el portal pide la URL del backend, la API key y el
 * nombre del lector, y los guarda en NVS. Asi el mismo firmware sirve en
 * cualquier red (casa, escuela, hotspot) sin recompilar ni reflashear.
 */
namespace ConfigPortal {

/// Nombre de la red WiFi que emite el lector mientras el portal esta abierto.
constexpr const char* kApName = "AAM-Setup";

/**
 * Conecta el WiFi y, si hace falta, abre el portal.
 *
 * El portal se abre si `forcePortal` es true, si `cfg` esta incompleta
 * (falta URL o API key) o si no logra conectarse a la red guardada.
 * Lo que se cargue en el portal se guarda en NVS y se aplica sobre `cfg`.
 *
 * @return true si quedo conectado al WiFi.
 */
bool connect(DeviceConfig& cfg, IDisplay& display, bool forcePortal);

} // namespace ConfigPortal

#endif // CONFIGPORTAL_H
