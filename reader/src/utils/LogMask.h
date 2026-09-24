#ifndef LOGMASK_H
#define LOGMASK_H

#include <string>

/**
 * @brief Enmascara un identificador personal (DNI, UID de pulsera) antes de
 * imprimirlo por serial.
 *
 * El monitor serial queda abierto en el banco de pruebas y sus capturas
 * terminan en issues o chats: el DNI y el UID completos identifican a un
 * alumno (plan-correccion-falacias 4, "Logs PII"). Los últimos dígitos
 * alcanzan para correlacionar una lectura al depurar.
 *
 * Ejemplo: maskTail("40111222") → "*****222".
 */
inline std::string maskTail(const std::string& value, size_t visible = 3) {
    if (value.size() <= visible) {
        return std::string(value.size(), '*');
    }
    return std::string(value.size() - visible, '*') + value.substr(value.size() - visible);
}

#endif // LOGMASK_H
