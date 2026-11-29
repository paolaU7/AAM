# AAM — Automatic Attendance Manager

Sistema integral de control de asistencia escolar basado en tótems ESP32 (lectura NFC de pulseras NFC + teclado 3x4 para DNI + buffer offline en LittleFS), backend en **Go + PostgreSQL** y consola web en **Flutter Web** enfocada en la operación de tótems y vinculación NFC en tiempo real.

---

## Arquitectura del Proyecto

```
C:\vecchio\aam
├── reader/          # Firmware ESP32 PlatformIO (versión estable previa al 21/11, renombrada a AAM-Setup)
├── backend/         # API REST + SSE en Go (Chi + pgx/PostgreSQL + store en memoria opcional)
├── frontend/        # Consola Web en Flutter Web (SSE en vivo, Web de Vinculación, Flota de Tótems)
├── docs/            # Contrato del lector ESP32 y referencia de integración
├── scripts/         # Scripts de arranque local (dev.ps1)
└── docker-compose.yml
```

### 1. Firmware `reader/` (ESP32)
Reutiliza la arquitectura previa al refactor FreeRTOS:
- Lectura NFC PN532 (`NfcReader`) y teclado matricial 3x4 + Serial (`DniInputHandler`).
- Cola offline resiliente en LittleFS (`LittleFsBuffer`) con clasificación `SyncOutcome` (`Accepted` / `RetryLater` / `Rejected` a cuarentena) y reconstrucción horaria por `BootSession` (`aam-boot`).
- Portal cautivo `WiFiManager` con SSID **`AAM-Setup`** y persistencia NVS en `aam-cfg`.
- Cliente HTTP (`EspHttpSyncClient`) contra `/device/health`, `/device/status`, `/device/attendance` y `/device/sync`.

### 2. Backend Go (`backend/`)
- **Auto-migración y seed demo** al iniciar (`AAM_AUTO_MIGRATE=true`, `AAM_SEED_DEMO=true`).
- Soporta **PostgreSQL** (`AAM_STORAGE=postgres`) o almacenamiento **en memoria** (`AAM_STORAGE=memory`) para pruebas instantáneas sin base de datos.
- **SSE en vivo (`/api/events/stream`)** con eventos: `card_scanned`, `device_mode_changed`, `pairing_success`, `device_heartbeat` y `attendance_recorded`.
- Cálculo horario en zona `America/Argentina/Buenos_Aires` (`UTC-3`).

### 3. Frontend Flutter Web (`frontend/`)
Cinco módulos enfocados en la operación de hardware y vinculación:
1. **Centro de Control**: KPIs del día, estado online real de tótems, ingresos en vivo y presentismo por curso.
2. **Web de Vinculación**: selector de estación, switch Asistencia ↔ Vinculación con contador regresivo, escucha de UID en vivo por SSE, alerta de propietario previo con reasignación confirmada y simulador NFC integrado.
3. **Tótems ESP32**: alta de dispositivos, entrega única de API Key, guía `AAM-Setup`, rotación/revocación de claves y simulador de pulseras NFC/DNI.
4. **Asistencia**: monitor filtrable, corrección rápida de estado, carga manual y exportación CSV.
5. **Alumnos y Ajustes**: padrón de alumnos, cursos con horarios/tolerancias y configuración general.

---

## Arranque Rápido Local

### Opción A: Sin PostgreSQL (modo memoria para probar todo al instante)
```powershell
cd C:\vecchio\aam
.\scripts\dev.ps1 -Storage memory
```

### Opción B: Con PostgreSQL local o Docker Compose
```powershell
cd C:\vecchio\aam
docker compose up --build
```
- Consola Web: `http://localhost:8080`
- Backend API: `http://localhost:8000`

### Migraciones de la base (Supabase)
Los cambios de estructura de la base se hacen con migraciones SQL controladas en
`backend/migrations/supabase/` (`<versión>.up.sql` y su reversión `<versión>.down.sql`).
Cada una corre en una transacción y queda registrada en la tabla `aam_schema_migrations`.

```bash
./aam.sh migrate status                 # aplicadas y pendientes
./aam.sh migrate -dry-run up            # ensaya y deshace (no cambia nada)
./aam.sh migrate up                     # aplica las pendientes (hacer backup antes)
./aam.sh migrate down <versión>         # revierte una migración
```

### Credenciales Demo
- **Admin:** `admin@aam.edu.ar` / `admin123`
- **Preceptor:** `preceptor@aam.edu.ar` / `preceptor123`
- **API Keys de tótems demo:** `aam_dev_totem_hall_01` y `aam_dev_totem_taller_02`
