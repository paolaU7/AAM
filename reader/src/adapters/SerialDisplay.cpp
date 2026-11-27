#include "SerialDisplay.h"

SerialDisplay::SerialDisplay(uint32_t durationMs)
    : _state(DISP_IDLE), _isPairingMode(false), _stateTimer(0), _durationMs(durationMs) {}

void SerialDisplay::begin() {
    showIdle();
}

void SerialDisplay::printBox(const std::string& title, const std::string& subtitle) {
    Serial.println("\n+------------------------------------+");
    Serial.printf("| %-34.34s |\n", title.c_str());
    Serial.printf("| %-34.34s |\n", subtitle.c_str());
    Serial.println("+------------------------------------+");
}

void SerialDisplay::setMessageState(DisplayState newState, bool inPairing) {
    _state = newState;
    _isPairingMode = inPairing;
    _stateTimer = millis();
}

void SerialDisplay::showIdle() {
    _state = DISP_IDLE;
    _isPairingMode = false;
    printBox("AAM ASISTENCIA", "Acerque su tarjeta o ingrese DNI");
}

void SerialDisplay::showSuccess(const std::string& name, const std::string& status) {
    setMessageState(DISP_SUCCESS, false);
    printBox("REGISTRO EXITOSO: " + status, name);
}

void SerialDisplay::showAlreadyRegistered(const std::string& name) {
    setMessageState(DISP_ALREADY_REGISTERED, false);
    printBox("YA REGISTRADO (TURNO ACTUAL)", name);
}

void SerialDisplay::showOfflineSaved() {
    setMessageState(DISP_OFFLINE_SAVED, false);
    printBox("GUARDADO OFFLINE (LITTLEFS)", "Sin conexion a red");
}

void SerialDisplay::showError(const std::string& line1, const std::string& line2) {
    setMessageState(DISP_ERROR, _isPairingMode);
    printBox("ERROR: " + line1, line2);
}

void SerialDisplay::showPairingIdle() {
    _state = DISP_PAIRING_IDLE;
    _isPairingMode = true;
    printBox("MODO VINCULACION", "Acerque tarjeta para asignar");
}

void SerialDisplay::showPairingRead(const std::string& uid) {
    setMessageState(DISP_PAIRING_READ, true);
    printBox("TARJETA LEIDA (VINCULACION)", "UID: " + uid);
}

void SerialDisplay::showPairingSuccess(const std::string& name) {
    setMessageState(DISP_PAIRING_SUCCESS, true);
    printBox("VINCULACION EXITOSA", "Alumno: " + name);
}

void SerialDisplay::update() {
    if (_state != DISP_IDLE && _state != DISP_PAIRING_IDLE) {
        if ((uint32_t)(millis() - _stateTimer) >= _durationMs) {
            if (_isPairingMode) {
                showPairingIdle();
            } else {
                showIdle();
            }
        }
    }
}
