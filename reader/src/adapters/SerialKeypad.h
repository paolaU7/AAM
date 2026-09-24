#ifndef SERIALKEYPAD_H
#define SERIALKEYPAD_H

#include "IKeypad.h"
#include <Arduino.h>

/**
 * @brief Adaptador para emulación de teclado mediante el Serial Monitor.
 *
 * Mapeo:
 *   - Dígitos '0'-'9': directo
 *   - '#' o Enter ('\n', '\r'): tecla '#' (Confirmar)
 *   - '*' o Backspace ('\b', ASCII 127): tecla '*' (Borrar / Cancelar)
 */
class SerialKeypad : public IKeypad {
public:
    void begin() override {}
    char getKey() override;
};

#endif // SERIALKEYPAD_H
