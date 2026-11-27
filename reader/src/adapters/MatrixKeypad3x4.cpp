#include "MatrixKeypad3x4.h"

const uint8_t MatrixKeypad3x4::defaultRowPins[NUM_ROWS] = {PIN_GND, 12, 14, 27};
const uint8_t MatrixKeypad3x4::defaultColPins[NUM_COLS] = {26, 25, 33};

const char MatrixKeypad3x4::KEYMAP[NUM_ROWS][NUM_COLS] = {
    {'1', '2', '3'},
    {'4', '5', '6'},
    {'7', '8', '9'},
    {'*', '0', '#'}
};

MatrixKeypad3x4::MatrixKeypad3x4(const uint8_t rowPins[NUM_ROWS],
                                 const uint8_t colPins[NUM_COLS])
    : _lastKey('\0'), _candidateKey('\0'), _lastDebounceTime(0) {
    for (uint8_t r = 0; r < NUM_ROWS; ++r) {
        _rowPins[r] = (rowPins != nullptr) ? rowPins[r] : defaultRowPins[r];
    }
    for (uint8_t c = 0; c < NUM_COLS; ++c) {
        _colPins[c] = (colPins != nullptr) ? colPins[c] : defaultColPins[c];
    }
}

void MatrixKeypad3x4::begin() {
    for (uint8_t c = 0; c < NUM_COLS; ++c) {
        pinMode(_colPins[c], INPUT_PULLUP);
    }
    for (uint8_t r = 0; r < NUM_ROWS; ++r) {
        if (_rowPins[r] != PIN_GND) {
            pinMode(_rowPins[r], INPUT_PULLUP);
        }
    }
}

char MatrixKeypad3x4::getKey() {
    char currentKey = '\0';

    for (uint8_t r = 0; r < NUM_ROWS; ++r) {
        int8_t detectedCol = -1;

        if (_rowPins[r] != PIN_GND) {
            pinMode(_rowPins[r], OUTPUT);
            digitalWrite(_rowPins[r], LOW);
            delayMicroseconds(30);
        }

        for (uint8_t c = 0; c < NUM_COLS; ++c) {
            if (digitalRead(_colPins[c]) == LOW) {
                detectedCol = static_cast<int8_t>(c);
                break;
            }
        }

        if (_rowPins[r] != PIN_GND) {
            pinMode(_rowPins[r], INPUT_PULLUP);
            delayMicroseconds(30);

            if (detectedCol >= 0) {
                // Si al liberar la fila a INPUT_PULLUP la columna sigue en LOW,
                // el contacto real es contra GND (Fila 0: '1', '2', '3').
                if (digitalRead(_colPins[detectedCol]) == LOW) {
                    currentKey = KEYMAP[0][detectedCol];
                } else {
                    currentKey = KEYMAP[r][detectedCol];
                }
            }
        } else if (detectedCol >= 0) {
            currentKey = KEYMAP[0][detectedCol];
        }

        if (currentKey != '\0') {
            break;
        }
    }

    uint32_t now = millis();
    if (currentKey != _candidateKey) {
        _candidateKey = currentKey;
        _lastDebounceTime = now;
    }

    if ((uint32_t)(now - _lastDebounceTime) >= DEBOUNCE_MS) {
        if (currentKey != _lastKey) {
            _lastKey = currentKey;
            if (_lastKey != '\0') {
                return _lastKey;
            }
        }
    }

    return '\0';
}
