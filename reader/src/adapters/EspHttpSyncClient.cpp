#include "EspHttpSyncClient.h"

#include <Arduino.h>
#include <HTTPClient.h>
#include <WiFi.h>
#include <ArduinoJson.h>

EspHttpSyncClient::EspHttpSyncClient(uint8_t maxRetries)
    : _maxRetries(maxRetries) {}

int EspHttpSyncClient::postOnce(const AttendanceRecord& record,
                                const DeviceConfig& config,
                                SyncResponse& outResponse) {
    HTTPClient http;

    if (!http.begin(config.attendanceEndpoint().c_str())) {
        Serial.println("[HTTP] Error al inicializar conexión.");
        return -1;
    }

    // Headers
    http.addHeader("Content-Type", "application/json");
    http.addHeader("X-API-Key", config.apiKey.c_str());
    std::string authHeader = "Bearer " + config.apiKey;
    http.addHeader("Authorization", authHeader.c_str());

    // Serializar el registro a JSON con ArduinoJson v7
    JsonDocument doc;
    doc["id"] = record.recordId;
    doc["record_id"] = record.recordId;
    if (!record.tagUid.empty()) {
        doc["tag_uid"] = record.tagUid;
    }
    if (!record.dni.empty()) {
        doc["dni"] = record.dni;
    }
    doc["device_id"]   = record.deviceId;
    // Sin hora confiable no se manda ninguna: el backend usa entonces la hora
    // de recepción, correcta solo para una lectura en vivo. main.cpp nunca
    // envía un registro del buffer sin hora (docs/contrato_lector.md §3).
    if (!record.recordedAt.empty()) {
        doc["recorded_at"] = record.recordedAt;
        doc["entry_timestamp"] = record.recordedAt;
    }

    std::string jsonPayload;
    serializeJson(doc, jsonPayload);

    int httpCode = http.POST(jsonPayload.c_str());
    outResponse.httpCode = httpCode;

    if (httpCode > 0) {
        Serial.printf("[HTTP] POST → %d\n", httpCode);
        String responseBody = http.getString();
        if (httpCode == 200 || httpCode == 201) {
            JsonDocument resDoc;
            DeserializationError err = deserializeJson(resDoc, responseBody);
            if (!err) {
                outResponse.stored = resDoc["stored"] | (httpCode == 201);
                outResponse.alreadyRegistered = resDoc["already_registered"] | (httpCode == 200);
                if (resDoc["student_name"].is<const char*>()) {
                    outResponse.studentName = resDoc["student_name"].as<std::string>();
                }
                if (resDoc["status"].is<const char*>()) {
                    outResponse.status = resDoc["status"].as<std::string>();
                }
            } else {
                outResponse.stored = (httpCode == 201);
                outResponse.alreadyRegistered = (httpCode == 200);
            }
            outResponse.success = true;
        } else if (httpCode == 409) {
            Serial.println("[HTTP] Registro ya existente (409). OK.");
            outResponse.alreadyRegistered = true;
            outResponse.success = true;
        } else {
            Serial.printf("[HTTP] Body: %s\n", responseBody.c_str());
        }
    } else {
        Serial.printf("[HTTP] Error de conexión: %s\n",
                      http.errorToString(httpCode).c_str());
    }

    http.end();
    return httpCode;
}

SyncResponse EspHttpSyncClient::syncRecord(const AttendanceRecord& record,
                                          const DeviceConfig& config) {
    SyncResponse response;

    // Sin URL o API key no hay a quien enviar: antes se intentaba igual con una
    // URL vacia y se perdian ~7 s en reintentos. httpCode queda en 0, que se
    // clasifica como RetryLater y la lectura va al buffer offline.
    if (!config.isComplete()) {
        Serial.println("[HTTP] Lector sin configurar (falta URL o API key). No se envia.");
        return response;
    }

    if (WiFi.status() != WL_CONNECTED) {
        Serial.println("[HTTP] Sin conexión WiFi. Abortando sync.");
        return response;
    }

    uint32_t backoffMs = 1000;

    for (uint8_t attempt = 0; attempt <= _maxRetries; ++attempt) {
        if (attempt > 0) {
            Serial.printf("[HTTP] Reintento %d/%d en %lu ms...\n",
                          attempt, _maxRetries, backoffMs);
            delay(backoffMs);
            backoffMs *= 2;
        }

        int httpCode = postOnce(record, config, response);

        if (httpCode == 200 || httpCode == 201 || httpCode == 409) {
            return response;
        }

        if (httpCode >= 400 && httpCode < 500) {
            Serial.printf("[HTTP] Error de cliente %d. No reintentable.\n", httpCode);
            return response;
        }
    }

    Serial.println("[HTTP] Agotados todos los reintentos.");
    return response;
}
