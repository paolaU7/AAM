#ifndef LCDDISPLAY_H
#define LCDDISPLAY_H

#include "IDisplay.h"
#include <Arduino.h>
#include <LiquidCrystal_I2C.h>

class LcdDisplay : public IDisplay {
public:
    explicit LcdDisplay(uint8_t address = 0x27, uint8_t cols = 16, uint8_t rows = 2, uint32_t durationMs = 3000);
    ~LcdDisplay() override = default;

    void begin() override;
    void showIdle() override;
    void showSuccess(const std::string& name, const std::string& status) override;
    void showAlreadyRegistered(const std::string& name) override;
    void showOfflineSaved() override;
    void showError(const std::string& line1, const std::string& line2) override;
    void showPairingIdle() override;
    void showPairingRead(const std::string& uid) override;
    void showPairingSuccess(const std::string& name) override;
    void update() override;

    DisplayState getState() const { return _state; }

private:
    void renderLines(const std::string& line1, const std::string& line2);
    void setMessageState(DisplayState newState, bool inPairing);
    std::string formatLine(const std::string& text) const;

    LiquidCrystal_I2C _lcd;
    uint8_t _cols;
    uint8_t _rows;
    DisplayState _state;
    bool _isPairingMode;
    uint32_t _stateTimer;
    uint32_t _durationMs;
};

#endif // LCDDISPLAY_H
