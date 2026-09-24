-- AAM (Automatic Attendance Manager) - PostgreSQL Schema
-- Idempotent DDL designed for automatic migrations on startup.

CREATE TABLE IF NOT EXISTS users (
    id            TEXT PRIMARY KEY,
    email         TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    full_name     TEXT NOT NULL,
    role          TEXT NOT NULL CHECK (role IN ('admin', 'operator')),
    is_active     BOOLEAN NOT NULL DEFAULT TRUE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS school_config (
    id                      INT PRIMARY KEY CHECK (id = 1),
    institution_name        TEXT NOT NULL,
    default_start_time      TEXT NOT NULL,
    late_tolerance_minutes  INT NOT NULL DEFAULT 15,
    absent_after_minutes    INT NOT NULL DEFAULT 60,
    pairing_timeout_seconds INT NOT NULL DEFAULT 600,
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS courses (
    id                     TEXT PRIMARY KEY,
    name                   TEXT NOT NULL UNIQUE,
    shift                  TEXT NOT NULL DEFAULT 'morning',
    year_level             INT NOT NULL DEFAULT 1,
    division               TEXT NOT NULL DEFAULT 'A',
    start_time             TEXT NOT NULL DEFAULT '07:30',
    late_tolerance_minutes INT NOT NULL DEFAULT 15,
    is_active              BOOLEAN NOT NULL DEFAULT TRUE,
    created_at             TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS students (
    id         TEXT PRIMARY KEY,
    first_name TEXT NOT NULL,
    last_name  TEXT NOT NULL,
    dni        TEXT NOT NULL UNIQUE,
    course_id  TEXT NOT NULL REFERENCES courses(id) ON DELETE RESTRICT,
    is_active  BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS nfc_cards (
    id          TEXT PRIMARY KEY,
    nfc_uid     TEXT NOT NULL UNIQUE,
    student_id  TEXT NOT NULL UNIQUE REFERENCES students(id) ON DELETE CASCADE,
    assigned_by TEXT REFERENCES users(id) ON DELETE SET NULL,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS totems (
    id             TEXT PRIMARY KEY,
    name           TEXT NOT NULL,
    location       TEXT NOT NULL DEFAULT '',
    api_key_hash   TEXT NOT NULL UNIQUE,
    api_key_prefix TEXT NOT NULL,
    is_revoked     BOOLEAN NOT NULL DEFAULT FALSE,
    last_seen_at   TIMESTAMPTZ,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS attendance_records (
    id              TEXT PRIMARY KEY,
    student_id      TEXT NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    course_id       TEXT NOT NULL REFERENCES courses(id) ON DELETE RESTRICT,
    totem_id        TEXT REFERENCES totems(id) ON DELETE SET NULL,
    status          TEXT NOT NULL CHECK (status IN ('present', 'late', 'absent_with_presence', 'absent')),
    source          TEXT NOT NULL CHECK (source IN ('nfc', 'dni', 'manual')),
    entry_timestamp TIMESTAMPTZ NOT NULL,
    attendance_date DATE NOT NULL,
    note            TEXT NOT NULL DEFAULT '',
    recorded_by     TEXT REFERENCES users(id) ON DELETE SET NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (student_id, attendance_date)
);

-- Grupos de taller por curso (Taller A, B, C...). Un alumno tiene como máximo uno.
CREATE TABLE IF NOT EXISTS workshop_groups (
    id         TEXT PRIMARY KEY,
    course_id  TEXT NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
    label      TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (course_id, label)
);
ALTER TABLE students ADD COLUMN IF NOT EXISTS workshop_group_id TEXT REFERENCES workshop_groups(id) ON DELETE SET NULL;

-- Divisiones por año (los 7 años son fijos; mínimo 3 divisiones, se aplica en la app).
CREATE TABLE IF NOT EXISTS year_structure (
    grade_year     INT PRIMARY KEY CHECK (grade_year BETWEEN 1 AND 7),
    division_count INT NOT NULL CHECK (division_count > 0)
);

-- Cursos asignados a cada preceptor (un curso tiene un solo preceptor).
CREATE TABLE IF NOT EXISTS preceptor_courses (
    preceptor_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    course_id    TEXT NOT NULL UNIQUE REFERENCES courses(id) ON DELETE CASCADE,
    PRIMARY KEY (preceptor_id, course_id)
);

CREATE INDEX IF NOT EXISTS idx_students_course ON students(course_id);
CREATE INDEX IF NOT EXISTS idx_attendance_date ON attendance_records(attendance_date);
CREATE INDEX IF NOT EXISTS idx_attendance_course_date ON attendance_records(course_id, attendance_date);
