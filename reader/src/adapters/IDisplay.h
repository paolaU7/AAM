#ifndef IDISPLAY_H
#define IDISPLAY_H

#include <string>

enum DisplayState {
    DISP_IDLE,
    DISP_SCANNING,
    DISP_SUCCESS,
    DISP_ALREADY_REGISTERED,
    DISP_OFFLINE_SAVED,
    DISP_ERROR,
    DISP_PAIRING_IDLE,
    DISP_PAIRING_READ,
    DISP_PAIRING_SUCCESS
};

class IDisplay {
public:
    virtual ~IDisplay() = default;
    virtual void begin() = 0;
    virtual void showIdle() = 0;
    virtual void showSuccess(const std::string& name, const std::string& status) = 0;
    virtual void showAlreadyRegistered(const std::string& name) = 0;
    virtual void showOfflineSaved() = 0;
    virtual void showError(const std::string& line1, const std::string& line2) = 0;
    virtual void showPairingIdle() = 0;
    virtual void showPairingRead(const std::string& uid) = 0;
    virtual void showPairingSuccess(const std::string& name) = 0;
    virtual void update() = 0; // Maneja el timeout de retorno a idle con millis()
};

#endif // IDISPLAY_H
