#ifndef BOOTSESSION_H
#define BOOTSESSION_H

#include <stdint.h>

/**
 * @brief Identificador del arranque actual del lector.
 *
 * Una lectura hecha con el reloj sin sincronizar guarda el millis() del
 * momento; ese valor solo permite reconstruir la hora real dentro del mismo
 * arranque, porque millis() vuelve a 0 al reiniciar. El contador persiste en
 * NVS (namespace "aam-boot") y aumenta en cada arranque, así se distingue una
 * lectura de este arranque de una anterior (plan-correccion-falacias 1.c).
 */
namespace BootSession {

/// Incrementa el contador persistido. Llamar una vez al inicio de setup().
/// Si NVS falla devuelve 0, que nunca coincide con un arranque válido: las
/// lecturas sin hora de ese arranque van a cuarentena en vez de recibir una
/// hora inventada.
uint32_t begin();

/// Identificador del arranque actual (0 si begin() no se llamó o falló).
uint32_t id();

} // namespace BootSession

#endif // BOOTSESSION_H
