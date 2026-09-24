#ifndef IKEYPAD_H
#define IKEYPAD_H

/**
 * @brief Interfaz abstracta para lectura de teclados (físicos o emulados).
 */
class IKeypad {
public:
    virtual ~IKeypad() = default;

    /**
     * @brief Inicializa los pines o interfaces de entrada del teclado.
     */
    virtual void begin() {}

    /**
     * @brief Sondea una tecla presionada.
     * @return El carácter presionado ('0'-'9', '*', '#'), o '\0' si no hay nueva pulsación.
     */
    virtual char getKey() = 0;
};

#endif // IKEYPAD_H
