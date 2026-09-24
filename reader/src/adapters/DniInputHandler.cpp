#include "DniInputHandler.h"
#include "../utils/LogMask.h"

DniInputHandler::DniInputHandler(IKeypad* keypad, TimeFn timeFn)
    : _keypad(keypad), _timeFn(timeFn), _keyCallback(nullptr), _lastActivityMs(0) {}

void DniInputHandler::begin() {
    if (_keypad) {
        _keypad->begin();
    }
    _buffer.clear();
    _lastActivityMs = 0;
}

uint32_t DniInputHandler::nowMs() const {
    if (_timeFn) {
        return _timeFn();
    }
    return millis();
}

void DniInputHandler::reset() {
    _buffer.clear();
    _lastActivityMs = 0;
}

bool DniInputHandler::pollDni(std::string& outDni) {
    if (!_keypad) {
        return false;
    }

    uint32_t now = nowMs();

    // 1. Verificar timeout de inactividad
    if (!_buffer.empty() && (now - _lastActivityMs >= INACTIVITY_TIMEOUT_MS)) {
        Serial.println("[DNI] Timeout de inactividad (10s). Entrada reiniciada.");
        reset();
        return false;
    }

    // 2. Leer tecla
    char key = _keypad->getKey();
    if (key == '\0') {
        return false;
    }

    _lastActivityMs = now;

    if (_keyCallback) {
        _keyCallback(key);
    }

    // 3. Procesar tecla
    if (key >= '0' && key <= '9') {
        if (_buffer.length() < MAX_DIGITS) {
            _buffer += key;
            Serial.printf("[DNI] Digito '%c' recibido. DNI actual: %s\n", key, _buffer.c_str());
        } else {
            Serial.println("[DNI] Limite de 8 digitos alcanzado. Presione '#' para confirmar o '*' para borrar.");
        }
        return false;
    }

    if (key == '*') {
        if (!_buffer.empty()) {
            _buffer.pop_back();
            Serial.printf("[DNI] Digito borrado. DNI actual: %s\n", _buffer.c_str());
        } else {
            Serial.println("[DNI] Buffer vacio. Entrada cancelada.");
        }
        return false;
    }

    if (key == '#') {
        if (_buffer.length() >= MIN_DIGITS && _buffer.length() <= MAX_DIGITS) {
            outDni = _buffer;
            Serial.printf("[DNI] DNI confirmado: %s\n", maskTail(outDni).c_str());
            reset();
            return true;
        } else {
            Serial.printf("[DNI] Error: El DNI debe tener entre 7 y 8 digitos (ingresados: %d).\n",
                          static_cast<int>(_buffer.length()));
            reset();
            return false;
        }
    }

    return false;
}
