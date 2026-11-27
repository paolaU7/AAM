#ifndef SERIALDISPLAY_H
#define SERIALDISPLAY_H

#include "IDisplay.h"
#include <Arduino.h>

class SerialDisplay : public IDisplay {
public:
    explicit SerialDisplay(uint32_t messageDurationMs = 3000);
    ~SerialDisplay() override = default;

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
    void printBox(const std::string& title, const std::string& subtitle);
    void setMessageState(DisplayState newState, bool inPairing);

    DisplayState _state;
    bool _isPairingMode;
    uint32_t _stateTimer;
    uint32_t _durationMs;
};

#endif // SERIALDISPLAY_H
