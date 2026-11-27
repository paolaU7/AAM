#include <Arduino.h>
#include <string>
#include <unity.h>

#include "../src/domain/AttendanceRecord.h"
#include "../src/utils/UlidGenerator.h"
#include "../src/adapters/IKeypad.h"
#include "../src/adapters/DniInputHandler.h"
#include "../src/adapters/SerialDisplay.h"
#include "../src/adapters/HttpSyncClient.h"
#include "../src/domain/SyncOutcome.h"
#include "../src/utils/TimeProvider.h"

// Mock de teclado para tests unitarios
class MockKeypad : public IKeypad {
public:
    std::string keysToPress;
    size_t index = 0;

    void setSequence(const std::string& seq) {
        keysToPress = seq;
        index = 0;
    }

    char getKey() override {
        if (index < keysToPress.size()) {
            return keysToPress[index++];
        }
        return '\0';
    }
};

static uint32_t simulatedTime = 1000;
static uint32_t getSimulatedTime() {
    return simulatedTime;
}

// Se ejecuta antes de cada prueba
void setUp(void) {
    simulatedTime = 1000;
}

// Se ejecuta después de cada prueba
void tearDown(void) {
}

void test_attendance_record_struct(void) {
    AttendanceRecord record;
    record.recordId = "01J5X3A";
    record.tagUid = "04A3B2C1";
    record.deviceId = "TEST-DEVICE";
    record.recordedAt = "2026-08-20T12:00:00Z";

    TEST_ASSERT_EQUAL_STRING("01J5X3A", record.recordId.c_str());
    TEST_ASSERT_EQUAL_STRING("04A3B2C1", record.tagUid.c_str());
    TEST_ASSERT_EQUAL_STRING("TEST-DEVICE", record.deviceId.c_str());
}

void test_attendance_record_dni_struct(void) {
    AttendanceRecord record;
    record.recordId = "01J5X3A";
    record.dni = "40111222";
    record.deviceId = "TEST-DEVICE";
    record.recordedAt = "2026-08-20T12:00:00Z";

    TEST_ASSERT_EQUAL_STRING("01J5X3A", record.recordId.c_str());
    TEST_ASSERT_EQUAL_STRING("40111222", record.dni.c_str());
    TEST_ASSERT_EQUAL_STRING("", record.tagUid.c_str());
}

void test_ulid_generator_length(void) {
    uint64_t timestamp = 1691308992000; // Timestamp arbitrario
    std::string ulid = UlidGenerator::generateUlid(timestamp);
    
    // Un ULID estándar siempre tiene exactamente 26 caracteres de longitud
    TEST_ASSERT_EQUAL_INT(26, ulid.length());
}

void test_ulid_generator_randomness(void) {
    uint64_t timestamp = 1691308992000;
    
    std::string ulid1 = UlidGenerator::generateUlid(timestamp);
    std::string ulid2 = UlidGenerator::generateUlid(timestamp);
    
    // Incluso con el mismo timestamp, los 80 bits de entropía deben asegurar que sean distintos
    TEST_ASSERT_NOT_EQUAL(0, ulid1.compare(ulid2));
}

void test_dni_handler_valid_8_digits(void) {
    MockKeypad mock;
    mock.setSequence("40111222#");
    DniInputHandler handler(&mock, getSimulatedTime);
    handler.begin();

    std::string resultDni;
    bool completed = false;
    while (mock.index < mock.keysToPress.size()) {
        if (handler.pollDni(resultDni)) {
            completed = true;
            break;
        }
    }
    TEST_ASSERT_TRUE(completed);
    TEST_ASSERT_EQUAL_STRING("40111222", resultDni.c_str());
}

void test_dni_handler_valid_7_digits(void) {
    MockKeypad mock;
    mock.setSequence("8999123#");
    DniInputHandler handler(&mock, getSimulatedTime);
    handler.begin();

    std::string resultDni;
    bool completed = false;
    while (mock.index < mock.keysToPress.size()) {
        if (handler.pollDni(resultDni)) {
            completed = true;
            break;
        }
    }
    TEST_ASSERT_TRUE(completed);
    TEST_ASSERT_EQUAL_STRING("8999123", resultDni.c_str());
}

void test_dni_handler_reject_short_dni(void) {
    MockKeypad mock;
    mock.setSequence("12345#");
    DniInputHandler handler(&mock, getSimulatedTime);
    handler.begin();

    std::string resultDni;
    bool completed = false;
    while (mock.index < mock.keysToPress.size()) {
        if (handler.pollDni(resultDni)) {
            completed = true;
            break;
        }
    }
    TEST_ASSERT_FALSE(completed);
    TEST_ASSERT_EQUAL_STRING("", handler.getCurrentBuffer().c_str());
}

void test_dni_handler_backspace(void) {
    MockKeypad mock;
    mock.setSequence("401112229*#"); // Escribe 9, borra con '*', confirma '#'
    DniInputHandler handler(&mock, getSimulatedTime);
    handler.begin();

    std::string resultDni;
    bool completed = false;
    while (mock.index < mock.keysToPress.size()) {
        if (handler.pollDni(resultDni)) {
            completed = true;
            break;
        }
    }
    TEST_ASSERT_TRUE(completed);
    TEST_ASSERT_EQUAL_STRING("40111222", resultDni.c_str());
}

void test_dni_handler_inactivity_timeout(void) {
    MockKeypad mock;
    mock.setSequence("40111");
    simulatedTime = 1000;
    DniInputHandler handler(&mock, getSimulatedTime);
    handler.begin();

    std::string resultDni;
    while (mock.index < mock.keysToPress.size()) {
        handler.pollDni(resultDni);
    }
    TEST_ASSERT_EQUAL_STRING("40111", handler.getCurrentBuffer().c_str());

    // Avanzamos el tiempo más de 10 segundos
    simulatedTime += 10001;
    handler.pollDni(resultDni);
    TEST_ASSERT_EQUAL_STRING("", handler.getCurrentBuffer().c_str());
}

void test_serial_display_states(void) {
    SerialDisplay disp;
    disp.begin();
    TEST_ASSERT_EQUAL_INT(DISP_IDLE, disp.getState());

    disp.showSuccess("Juan Perez", "PRESENTE");
    TEST_ASSERT_EQUAL_INT(DISP_SUCCESS, disp.getState());

    disp.showAlreadyRegistered("Juan Perez");
    TEST_ASSERT_EQUAL_INT(DISP_ALREADY_REGISTERED, disp.getState());

    disp.showOfflineSaved();
    TEST_ASSERT_EQUAL_INT(DISP_OFFLINE_SAVED, disp.getState());

    disp.showPairingIdle();
    TEST_ASSERT_EQUAL_INT(DISP_PAIRING_IDLE, disp.getState());

    disp.showPairingRead("04A1B2C3");
    TEST_ASSERT_EQUAL_INT(DISP_PAIRING_READ, disp.getState());

    disp.showPairingSuccess("Juan Perez");
    TEST_ASSERT_EQUAL_INT(DISP_PAIRING_SUCCESS, disp.getState());
}

void test_sync_response_struct(void) {
    SyncResponse resp;
    resp.success = true;
    resp.stored = true;
    resp.alreadyRegistered = false;
    resp.studentName = "Juan Perez";
    resp.status = "present";
    resp.httpCode = 201;

    TEST_ASSERT_TRUE(resp.success);
    TEST_ASSERT_TRUE(resp.stored);
    TEST_ASSERT_FALSE(resp.alreadyRegistered);
    TEST_ASSERT_EQUAL_STRING("Juan Perez", resp.studentName.c_str());
    TEST_ASSERT_EQUAL_INT(201, resp.httpCode);
}

// Tabla de docs/contrato_lector.md §4 (plan-correccion-falacias 1.b).
void test_sync_outcome_accepted(void) {
    TEST_ASSERT_TRUE(classifySyncResult(201) == SyncOutcome::Accepted);
    TEST_ASSERT_TRUE(classifySyncResult(200) == SyncOutcome::Accepted);
    TEST_ASSERT_TRUE(classifySyncResult(409) == SyncOutcome::Accepted);
}

void test_sync_outcome_retry_later(void) {
    // Sin respuesta (sin WiFi = 0, error de conexión de HTTPClient < 0)
    TEST_ASSERT_TRUE(classifySyncResult(0) == SyncOutcome::RetryLater);
    TEST_ASSERT_TRUE(classifySyncResult(-1) == SyncOutcome::RetryLater);
    // Problemas del lector o del backend, no del registro
    TEST_ASSERT_TRUE(classifySyncResult(401) == SyncOutcome::RetryLater);
    TEST_ASSERT_TRUE(classifySyncResult(403) == SyncOutcome::RetryLater);
    TEST_ASSERT_TRUE(classifySyncResult(408) == SyncOutcome::RetryLater);
    TEST_ASSERT_TRUE(classifySyncResult(429) == SyncOutcome::RetryLater);
    TEST_ASSERT_TRUE(classifySyncResult(500) == SyncOutcome::RetryLater);
    TEST_ASSERT_TRUE(classifySyncResult(503) == SyncOutcome::RetryLater);
}

void test_sync_outcome_rejected(void) {
    TEST_ASSERT_TRUE(classifySyncResult(400) == SyncOutcome::Rejected);
    TEST_ASSERT_TRUE(classifySyncResult(404) == SyncOutcome::Rejected);
    TEST_ASSERT_TRUE(classifySyncResult(413) == SyncOutcome::Rejected);
    TEST_ASSERT_TRUE(classifySyncResult(422) == SyncOutcome::Rejected);
}

// Hora de una lectura hecha antes de sincronizar el reloj (1.c).
void test_reconstruct_epoch_ms(void) {
    // Lectura a los 5 s del arranque; NTP sincroniza a los 65 s con epoch E.
    const int64_t e = 1760960102000LL;  // 2025-10-20T11:35:02Z
    TEST_ASSERT_TRUE(TimeProvider::reconstructEpochMs(e, 65000, 5000) == e - 60000);
    // Misma lectura después del desborde de millis() (~49 días)
    const uint32_t read = 0xFFFFF000u;           // 4096 ms antes del desborde
    const uint32_t now = 0x00000400u;            // 1024 ms después
    TEST_ASSERT_TRUE(TimeProvider::reconstructEpochMs(e, now, read) == e - 5120);
}

void test_format_iso8601_utc(void) {
    TEST_ASSERT_EQUAL_STRING("2025-10-20T11:35:02Z",
                             TimeProvider::formatIso8601Utc(1760960102LL).c_str());
}

void setup() {
    // Pausa para estabilizar la conexión serial antes de que Unity empiece a emitir los resultados
    delay(2000); 
    
    UNITY_BEGIN();
    
    RUN_TEST(test_attendance_record_struct);
    RUN_TEST(test_attendance_record_dni_struct);
    RUN_TEST(test_ulid_generator_length);
    RUN_TEST(test_ulid_generator_randomness);
    RUN_TEST(test_dni_handler_valid_8_digits);
    RUN_TEST(test_dni_handler_valid_7_digits);
    RUN_TEST(test_dni_handler_reject_short_dni);
    RUN_TEST(test_dni_handler_backspace);
    RUN_TEST(test_dni_handler_inactivity_timeout);
    RUN_TEST(test_serial_display_states);
    RUN_TEST(test_sync_response_struct);
    RUN_TEST(test_sync_outcome_accepted);
    RUN_TEST(test_sync_outcome_retry_later);
    RUN_TEST(test_sync_outcome_rejected);
    RUN_TEST(test_reconstruct_epoch_ms);
    RUN_TEST(test_format_iso8601_utc);
    
    UNITY_END();
}

void loop() {
    delay(100);
}
