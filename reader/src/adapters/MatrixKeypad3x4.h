#ifndef MATRIXKEYPAD3X4_H
#define MATRIXKEYPAD3X4_H

#include "IKeypad.h"
#include <Arduino.h>

/**
 * @brief Adaptador para teclado de membrana matricial 3x4 en ESP32.
 *
 * Mapeo físico:
 *   [ 1 ] [ 2 ] [ 3 ]
 *   [ 4 ] [ 5 ] [ 6 ]
 *   [ 7 ] [ 8 ] [ 9 ]
 *   [ * ] [ 0 ] [ # ]
 *
 * 4 Filas (Rows): R0 en GND (PIN_GND) y R1..R3 en escaneo open-drain (INPUT_PULLUP en reposo, OUTPUT LOW al escanear)
 * 3 Columnas (Cols): C1..C3 configuradas como INPUT_PULLUP
 */
class MatrixKeypad3x4 : public IKeypad {
public:
    static constexpr uint8_t NUM_ROWS = 4;
    static constexpr uint8_t NUM_COLS = 3;
    static constexpr uint8_t PIN_GND = 0xFF;

    /**
     * @brief Constructor con asignación de pines por defecto para ESP32.
     * Pinout verificado en NodeMCU-32S (conector 4x4 sobre tira 32..GND; GPIO 32 corresponde a A, B, C, D y se ignora):
     * Filas: PIN_GND (GND), 12, 14, 27
     * Columnas: 26, 25, 33
     */
    MatrixKeypad3x4(const uint8_t rowPins[NUM_ROWS] = defaultRowPins,
                    const uint8_t colPins[NUM_COLS] = defaultColPins);

    void begin() override;
    char getKey() override;

private:
    static const uint8_t defaultRowPins[NUM_ROWS];
    static const uint8_t defaultColPins[NUM_COLS];

    uint8_t _rowPins[NUM_ROWS];
    uint8_t _colPins[NUM_COLS];

    char _lastKey;
    char _candidateKey;
    uint32_t _lastDebounceTime;
    static constexpr uint32_t DEBOUNCE_MS = 25;

    static const char KEYMAP[NUM_ROWS][NUM_COLS];
};

#endif // MATRIXKEYPAD3X4_H
