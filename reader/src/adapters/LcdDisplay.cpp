#include "LcdDisplay.h"

LcdDisplay::LcdDisplay(uint8_t address, uint8_t cols, uint8_t rows, uint32_t durationMs)
    : _lcd(address, cols, rows),
      _cols(cols),
      _rows(rows),
      _state(DISP_IDLE),
      _isPairingMode(false),
      _stateTimer(0),
      _durationMs(durationMs) {}

void LcdDisplay::begin() {
    _lcd.init();
    _lcd.backlight();
    showIdle();
}

std::string LcdDisplay::formatLine(const std::string& text) const {
    if (text.length() >= _cols) {
        return text.substr(0, _cols);
    }
    std::string padded = text;
    padded.append(_cols - text.length(), ' ');
    return padded;
}

void LcdDisplay::renderLines(const std::string& line1, const std::string& line2) {
    _lcd.setCursor(0, 0);
    _lcd.print(formatLine(line1).c_str());
    _lcd.setCursor(0, 1);
    _lcd.print(formatLine(line2).c_str());
}

void LcdDisplay::setMessageState(DisplayState newState, bool inPairing) {
    _state = newState;
    _isPairingMode = inPairing;
    _stateTimer = millis();
}

void LcdDisplay::showIdle() {
    _state = DISP_IDLE;
    _isPairingMode = false;
    renderLines("AAM ASISTENCIA", "Acerque tarjeta");
}

void LcdDisplay::showSuccess(const std::string& name, const std::string& status) {
    setMessageState(DISP_SUCCESS, false);
    std::string tag = status.empty() ? "PRESENTE" : status;
    renderLines(name, "Estado: " + tag);
}

void LcdDisplay::showAlreadyRegistered(const std::string& name) {
    setMessageState(DISP_ALREADY_REGISTERED, false);
    renderLines(name, "Ya registrado");
}

void LcdDisplay::showOfflineSaved() {
    setMessageState(DISP_OFFLINE_SAVED, false);
    renderLines("Guardado local", "Sin conexion");
}

void LcdDisplay::showError(const std::string& line1, const std::string& line2) {
    setMessageState(DISP_ERROR, _isPairingMode);
    renderLines(line1, line2);
}

void LcdDisplay::showPairingIdle() {
    _state = DISP_PAIRING_IDLE;
    _isPairingMode = true;
    renderLines("MODO VINCULAR", "Acerque tarjeta");
}

void LcdDisplay::showPairingRead(const std::string& uid) {
    setMessageState(DISP_PAIRING_READ, true);
    renderLines("Tarjeta leida:", uid);
}

void LcdDisplay::showPairingSuccess(const std::string& name) {
    setMessageState(DISP_PAIRING_SUCCESS, true);
    renderLines("Vinculado OK:", name);
}

void LcdDisplay::update() {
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
