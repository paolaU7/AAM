#include "NfcReader.h"
#include <Arduino.h>
#include <Wire.h>

extern byte pn532_packetbuffer[];

namespace {

bool isAllSameByte(const uint8_t* buffer, uint8_t length, uint8_t value) {
    for (uint8_t i = 0; i < length; ++i) {
        if (buffer[i] != value) {
            return false;
        }
    }
    return true;
}

} // namespace

NfcReader::NfcReader() : _nfc(-1, -1) {
    // -1, -1 para usar I2C sin pines IRQ/RESET explícitos
}

bool NfcReader::begin() {
    Wire.begin(21, 22); // Inicializar explícitamente I2C en los pines por defecto del ESP32
    delay(1000);        // Esperar a que el módulo PN532 encienda y esté listo
    
    _nfc.begin();

    // Adafruit_I2CDevice::begin() invoca Wire.begin(), por lo que frecuencia y
    // timeout deben aplicarse después para que no sean sobrescritos.
    Wire.setClock(100000);
    Wire.setTimeOut(50);

    uint32_t versiondata = _nfc.getFirmwareVersion();
    if (!versiondata) {
        Serial.println("No se encontró el chip PN53x");
        return false;
    }

    Serial.print("Encontrado chip PN5"); 
    Serial.println((versiondata >> 24) & 0xFF, HEX);
    
    // Configurar para leer etiquetas RFID/NFC
    if (!_nfc.SAMConfig()) {
        Serial.println("[NFC] Error al configurar SAM del PN532");
        return false;
    }

    // Limitar reintentos de activación pasiva (~15 ms por sondeo) para que
    // InListPassiveTarget finalice solo y no deje al PN532 bloqueado en I2C.
    if (!_nfc.setPassiveActivationRetries(0x02)) {
        Serial.println("[NFC] Advertencia: no se pudo configurar passive activation retries.");
    } else {
        // Adafruit_PN532::setPassiveActivationRetries() valida el ACK pero no
        // consume la respuesta de 9 bytes de RFConfiguration del buffer I2C.
        delay(2);
        Wire.requestFrom((uint8_t)PN532_I2C_ADDRESS, (uint8_t)9);
        while (Wire.available()) {
            Wire.read();
        }
    }

    return true;
}

bool NfcReader::tryReadTag(std::string& outUid) {
    // Limpiar encabezado de respuesta previo para no aceptar residuos si
    // i2c_dev->read falla durante readDetectedPassiveTargetID.
    pn532_packetbuffer[5] = 0;
    pn532_packetbuffer[6] = 0;
    pn532_packetbuffer[7] = 0;

    // Buffer de 256 bytes para impedir desborde de pila si un error I2C
    // corrompe el byte de longitud (uint8_t) leído por la biblioteca.
    uint8_t uid[256] = {0};
    uint8_t uidLength = 0;

    bool success = _nfc.readPassiveTargetID(PN532_MIFARE_ISO14443A, uid, &uidLength, 50);

    if (!success) {
        return false;
    }

    if (pn532_packetbuffer[5] != PN532_PN532TOHOST ||
        pn532_packetbuffer[6] != PN532_RESPONSE_INLISTPASSIVETARGET) {
        Serial.println("[NFC] Respuesta I2C invalida del PN532. Lectura descartada.");
        return false;
    }

    if (uidLength != 4 && uidLength != 7 && uidLength != kMaxUidBytes) {
        Serial.printf("[NFC] Longitud de UID invalida (%u bytes). Lectura descartada.\n", uidLength);
        return false;
    }

    if (isAllSameByte(uid, uidLength, 0x00) || isAllSameByte(uid, uidLength, 0xFF)) {
        Serial.println("[NFC] UID nulo o corrupto (0x00/0xFF). Lectura descartada.");
        return false;
    }

    outUid = bytesToHexString(uid, uidLength);
    return true;
}

std::string NfcReader::bytesToHexString(const uint8_t* buffer, uint8_t length) {
    std::string hexStr = "";
    char hexChars[3];
    for (uint8_t i = 0; i < length; i++) {
        sprintf(hexChars, "%02X", buffer[i]);
        hexStr += hexChars;
    }
    return hexStr;
}
