# Contrato Lector ESP32 ↔ Backend AAM

Protocolo compatible 100% con el firmware `reader/` previo al refactor FreeRTOS (versión del 18/11 — vigente el 21/11).

## 1. Autenticación del tótem

Todas las rutas bajo `/device` requieren la API Key generada desde la consola web (**Tótems ESP32 → Registrar Tótem**).
El firmware la envía en ambos encabezados:

- `X-API-Key: <api_key>`
- `Authorization: Bearer <api_key>`

El backend valida el hash SHA-256 contra la tabla `totems`, rechaza claves inválidas con `401` y tótems revocados con `403`. Cada petición actualiza `last_seen_at` y emite `device_heartbeat` vía SSE.

## 2. Endpoints

| Método | Ruta | Uso | Respuesta |
|---|---|---|---|
| `GET` | `/device/health` | Verificación de red y API key | `200 {"status":"ok","device":{...}}` |
| `GET` | `/device/status` | Consulta periódica de modo cada 5 s | `200 {"status":"ok","mode":"attendance"|"pairing","timeout_seconds":N}` |
| `POST` | `/device/attendance` | Lectura individual en vivo (NFC o DNI) | En `attendance`: `201`/`200` o `422`/`400`. En `pairing`: `200 pairing_scanned` + SSE `card_scanned` |
| `POST` | `/device/sync` | Envío por lotes desde LittleFS | `200 {"accepted":[...],"duplicated":[...],"rejected":[...]}` o `413` si supera `AAM_DEVICE_SYNC_MAX_BATCH` |

## 3. Portal Cautivo `AAM-Setup`

1. Si el ESP32 no tiene configuración guardada o se mantiene presionado el botón `BOOT` durante 3 segundos, abre la red WiFi `AAM-Setup`.
2. Al ingresar a `http://192.168.4.1`, se configuran:
   - Red WiFi de la escuela
   - URL del backend con puerto (ej. `http://192.168.1.50:8000`)
   - API Key del tótem
   - Nombre identificador local del lector
3. Los datos quedan persistidos en NVS bajo el namespace `aam-cfg` (y contador de arranques en `aam-boot`).
