#ifndef COMPOSITEKEYPAD_H
#define COMPOSITEKEYPAD_H

#include "IKeypad.h"

/**
 * @brief Combina múltiples teclados (físico + serial emulado) en una sola interfaz.
 */
class CompositeKeypad : public IKeypad {
public:
    CompositeKeypad(IKeypad* k1, IKeypad* k2 = nullptr)
        : _k1(k1), _k2(k2) {}

    void begin() override {
        if (_k1) _k1->begin();
        if (_k2) _k2->begin();
    }

    char getKey() override {
        if (_k1) {
            char k = _k1->getKey();
            if (k != '\0') return k;
        }
        if (_k2) {
            char k = _k2->getKey();
            if (k != '\0') return k;
        }
        return '\0';
    }

private:
    IKeypad* _k1;
    IKeypad* _k2;
};

#endif // COMPOSITEKEYPAD_H
