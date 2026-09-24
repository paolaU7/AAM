-- 20261129_01_limpieza_esquema
-- Limpieza del esquema heredado (horarios, materias y docentes del sistema anterior) que AAM
-- no usa. Auditoría previa: ningún archivo del backend, frontend ni firmware referencia estos
-- objetos, las tablas están vacías y pg_stat_statements no registra consultas de aplicaciones.
--
-- Se ejecuta dentro de una transacción (cmd/aam-migrate). Si cualquiera de los controles
-- falla, se aborta todo y la base queda como estaba.
-- Reversión: 20261129_01_limpieza_esquema.down.sql

-- ---------------------------------------------------------------------------
-- Controles de seguridad: no se borra ningún dato.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
    t text;
    n bigint;
BEGIN
    FOREACH t IN ARRAY ARRAY['class_periods', 'course_subject_teachers', 'subject_applicability', 'subjects',
        'teachers', 'shift_breaks', 'shifts_config', 'schedule_exceptions', 'course_preceptor_temp_assignments',
        'preceptor_favorites', 'repeating_student_links']
    LOOP
        IF to_regclass('public.' || t) IS NOT NULL THEN
            EXECUTE format('SELECT count(*) FROM public.%I', t) INTO n;
            IF n > 0 THEN
                RAISE EXCEPTION 'Limpieza abortada: la tabla % tiene % fila(s).', t, n;
            END IF;
        END IF;
    END LOOP;

    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'users' AND column_name = 'created_by') THEN
        EXECUTE 'SELECT count(created_by) FROM public.users' INTO n;
        IF n > 0 THEN
            RAISE EXCEPTION 'Limpieza abortada: users.created_by tiene % valor(es).', n;
        END IF;
    END IF;

    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = 'public' AND table_name = 'attendance_records' AND column_name = 'synced_at') THEN
        EXECUTE 'SELECT count(*) FROM public.attendance_records
                 WHERE abs(extract(epoch FROM synced_at - created_at)) > 1' INTO n;
        IF n > 0 THEN
            RAISE EXCEPTION 'Limpieza abortada: attendance_records.synced_at difiere de created_at en % fila(s).', n;
        END IF;
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 1. Tablas sin uso (vacías). RESTRICT: falla si algo que se conserva depende de ellas.
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS
    public.class_periods,
    public.course_subject_teachers,
    public.subject_applicability,
    public.subjects,
    public.teachers,
    public.shift_breaks,
    public.shifts_config,
    public.schedule_exceptions,
    public.course_preceptor_temp_assignments,
    public.preceptor_favorites,
    public.repeating_student_links
    RESTRICT;

-- Control de migraciones del sistema anterior (goose). Lo reemplaza aam_schema_migrations.
DROP TABLE IF EXISTS public.goose_db_version RESTRICT;

-- ---------------------------------------------------------------------------
-- 2. Funciones de triggers que solo validaban las tablas eliminadas.
-- ---------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.enforce_basic_cycle_specialty_subject() RESTRICT;
DROP FUNCTION IF EXISTS public.enforce_course_subject_applicability() RESTRICT;
DROP FUNCTION IF EXISTS public.enforce_class_period_subject_type_context() RESTRICT;
DROP FUNCTION IF EXISTS public.enforce_class_period_workshop_group_course() RESTRICT;
DROP FUNCTION IF EXISTS public.enforce_class_period_no_shift_break_overlap() RESTRICT;

-- ---------------------------------------------------------------------------
-- 3. Tipos enum que solo usaban las tablas eliminadas.
-- ---------------------------------------------------------------------------
DROP TYPE IF EXISTS public.period_type RESTRICT;
DROP TYPE IF EXISTS public.subject_type RESTRICT;

-- ---------------------------------------------------------------------------
-- 4. Columnas sin uso. Sus CHECK se eliminan junto con ellas.
-- ---------------------------------------------------------------------------
-- Configuración de almuerzo, alertas y máximo de años del sistema anterior (AAM usa 7 años fijos
-- y guarda su configuración en aam_settings). Se conservan id y current_academic_year.
ALTER TABLE public.school_settings
    DROP COLUMN IF EXISTS max_grade_year,
    DROP COLUMN IF EXISTS lunch_start,
    DROP COLUMN IF EXISTS lunch_start_fifth_module,
    DROP COLUMN IF EXISTS lunch_end,
    DROP COLUMN IF EXISTS consecutive_absences_alert_threshold,
    DROP COLUMN IF EXISTS preceptor_temp_assignment_alert_days,
    DROP COLUMN IF EXISTS schedule_exception_alert_days;

-- Nunca se completa ni se lee (siempre NULL). Se elimina con su clave foránea.
ALTER TABLE public.users DROP COLUMN IF EXISTS created_by;

-- Redundante: idéntica a created_at en todas las filas (verificado arriba).
ALTER TABLE public.attendance_records DROP COLUMN IF EXISTS synced_at;

-- ---------------------------------------------------------------------------
-- 5. Índices innecesarios.
-- ---------------------------------------------------------------------------
-- Duplicado: nfc_bracelets_student_id_key ya indexa student_id (y además es único).
DROP INDEX IF EXISTS public.idx_nfc_bracelets_student;
-- Índice sobre un booleano: no sirve para filtrar (las consultas usan idx_students_course).
DROP INDEX IF EXISTS public.idx_students_active;
