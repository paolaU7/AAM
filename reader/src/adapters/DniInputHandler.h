#ifndef DNIINPUTHANDLER_H
#define DNIINPUTHANDLER_H

#include "IKeypad.h"
#include <Arduino.h>
#include <string>

/**
 * @brief Administrador de entrada y validación de DNI por teclado.
 *
 * Soporta:
 * - Acumulación de 7 u 8 dígitos
 * - '#' para confirmar
 * - '*' para borrar el último dígito / cancelar
 * - Timeout de inactividad de 10 segundos
 */
class DniInputHandler {
public:
    static constexpr uint8_t MIN_DIGITS = 7;
    static constexpr uint8_t MAX_DIGITS = 8;
    static constexpr uint32_t INACTIVITY_TIMEOUT_MS = 10000;

    typedef uint32_t (*TimeFn)();
    typedef void (*KeyCallback)(char key);

    explicit DniInputHandler(IKeypad* keypad, TimeFn timeFn = nullptr);

    void begin();

    /**
     * @brief Configura un callback para feedback visual/sonoro en cada tecla pulsada.
     */
    void setKeyCallback(KeyCallback cb) { _keyCallback = cb; }

    /**
     * @brief Sondea el teclado de forma no bloqueante.
     * @param outDni Si se completó y confirmó un DNI válido, se escribe aquí.
     * @return true si se confirmó un DNI válido, false en caso contrario.
     */
    bool pollDni(std::string& outDni);

    /**
     * @brief Retorna el buffer actual que se está ingresando.
     */
    const std::string& getCurrentBuffer() const { return _buffer; }

    /**
     * @brief Cancela y vacía el buffer actual.
     */
    void reset();

private:
    IKeypad* _keypad;
    TimeFn _timeFn;
    KeyCallback _keyCallback;
    std::string _buffer;
    uint32_t _lastActivityMs;

    uint32_t nowMs() const;
};

#endif // DNIINPUTHANDLER_H
