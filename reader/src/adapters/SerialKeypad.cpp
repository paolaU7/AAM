#include "SerialKeypad.h"

char SerialKeypad::getKey() {
    if (!Serial.available()) {
        return '\0';
    }

    int c = Serial.read();
    if (c == -1) {
        return '\0';
    }

    if (c >= '0' && c <= '9') {
        return static_cast<char>(c);
    }
    if (c == '*' || c == 8 || c == 127) { // '*' o backspace
        return '*';
    }
    if (c == '#' || c == '\n' || c == '\r') { // '#' o enter
        return '#';
    }

    return '\0';
}
