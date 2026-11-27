#ifndef NFCREADER_H
#define NFCREADER_H

#include <string>
#include <Adafruit_PN532.h>

class NfcReader {
public:
    // Tamano maximo de UID definido por ISO/IEC 14443-3 (UID triple).
    // El backend solo acepta 4 y 7 bytes, pero el buffer debe cubrir 10 para
    // que una tarjeta de UID triple no desborde la pila al leerse.
    static constexpr uint8_t kMaxUidBytes = 10;

    NfcReader();

    /**
     * Inicializa el módulo NFC y lo configura.
     * @return true si el lector fue encontrado e inicializado correctamente.
     */
    bool begin();
    
    /**
     * Intenta leer pasivamente el UID de una tarjeta ISO14443A (MIFARE, como
     * la SUBE). Solo lee el UID: no lee bloques ni se autentica contra sectores.
     * @param outUid String donde se guardará el UID leído en formato hexadecimal.
     * @return true si se detectó y leyó un UID.
     */
    bool tryReadTag(std::string& outUid);

private:
    Adafruit_PN532 _nfc;
    
    // Función auxiliar para convertir el buffer a string hex
    std::string bytesToHexString(const uint8_t* buffer, uint8_t length);
};

#endif // NFCREADER_H
