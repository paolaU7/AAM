#ifndef ESPHTTPSYNCCLIENT_H
#define ESPHTTPSYNCCLIENT_H

#include "HttpSyncClient.h"

class EspHttpSyncClient : public HttpSyncClient {
public:
    explicit EspHttpSyncClient(uint8_t maxRetries = 3);

    SyncResponse syncRecord(const AttendanceRecord& record, const DeviceConfig& config) override;

private:
    uint8_t _maxRetries;
    int postOnce(const AttendanceRecord& record, const DeviceConfig& config, SyncResponse& outResponse);
};

#endif // ESPHTTPSYNCCLIENT_H
