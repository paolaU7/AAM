-- Revierte 20261129_01_limpieza_esquema (generado desde la base antes de aplicarla).
-- Las tablas eliminadas estaban vacías salvo goose_db_version, cuyos datos se restauran abajo.

CREATE TYPE public.period_type AS ENUM ('class', 'recess', 'lunch');
CREATE TYPE public.subject_type AS ENUM ('curricular', 'workshop');

CREATE OR REPLACE FUNCTION public.enforce_basic_cycle_specialty_subject()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    v_is_basic BOOLEAN;
BEGIN
    SELECT is_basic_cycle INTO v_is_basic FROM specialties WHERE id = NEW.specialty_id;

    IF NEW.grade_year <= 3 AND NOT COALESCE(v_is_basic, FALSE) THEN
        RAISE EXCEPTION 'Una materia para 1ro a 3ro debe asociarse a la especialidad "Ciclo Básico" (grade_year=%).', NEW.grade_year;
    ELSIF NEW.grade_year >= 4 AND COALESCE(v_is_basic, FALSE) THEN
        RAISE EXCEPTION 'Una materia para 4to en adelante no puede asociarse a "Ciclo Básico" (grade_year=%).', NEW.grade_year;
    END IF;

    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_course_subject_applicability()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    v_grade_year   SMALLINT;
    v_specialty_id UUID;
    v_exists       BOOLEAN;
BEGIN
    SELECT grade_year, specialty_id INTO v_grade_year, v_specialty_id
    FROM courses WHERE id = NEW.course_id;

    SELECT EXISTS (
        SELECT 1 FROM subject_applicability
        WHERE subject_id = NEW.subject_id
          AND grade_year = v_grade_year
          AND specialty_id = v_specialty_id
    ) INTO v_exists;

    IF NOT v_exists THEN
        RAISE EXCEPTION 'La materia (%) no está habilitada para el año/especialidad de este curso.', NEW.subject_id;
    END IF;

    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_class_period_subject_type_context()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    v_subject_type subject_type;
BEGIN
    IF NEW.subject_id IS NOT NULL THEN
        SELECT subject_type INTO v_subject_type FROM subjects WHERE id = NEW.subject_id;

        IF v_subject_type = 'curricular' AND NEW.workshop_group_id IS NOT NULL THEN
            RAISE EXCEPTION 'La materia (%) es curricular y no puede usarse en un período de taller.', NEW.subject_id;
        ELSIF v_subject_type = 'workshop' AND NEW.workshop_group_id IS NULL THEN
            RAISE EXCEPTION 'La materia (%) es de taller y no puede usarse en un período curricular.', NEW.subject_id;
        END IF;
    END IF;

    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_class_period_workshop_group_course()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    v_group_course_id UUID;
BEGIN
    IF NEW.workshop_group_id IS NOT NULL THEN
        SELECT course_id INTO v_group_course_id FROM workshop_groups WHERE id = NEW.workshop_group_id;
        IF v_group_course_id IS DISTINCT FROM NEW.course_id THEN
            RAISE EXCEPTION 'workshop_group_id (%) no pertenece al course_id (%) de este período.', NEW.workshop_group_id, NEW.course_id;
        END IF;
    END IF;
    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_class_period_no_shift_break_overlap()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
DECLARE
    v_break RECORD;
BEGIN
    IF NEW.period_type = 'class' THEN
        FOR v_break IN
            SELECT label, start_time, end_time
            FROM shift_breaks
            WHERE shift = NEW.shift
              AND NEW.start_time < end_time
              AND NEW.end_time > start_time
        LOOP
            RAISE EXCEPTION 'El horario %-% se superpone con el recreo "%" (%-%) del turno %.',
                NEW.start_time, NEW.end_time, v_break.label, v_break.start_time, v_break.end_time, NEW.shift;
        END LOOP;
    END IF;

    RETURN NEW;
END;
$function$;

CREATE TABLE public.class_periods (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    course_id uuid NOT NULL,
    workshop_group_id uuid,
    day_of_week smallint NOT NULL,
    shift shift_type NOT NULL,
    period_order smallint NOT NULL,
    period_type period_type NOT NULL,
    subject_id uuid,
    teacher_id uuid,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    is_fifth_module boolean DEFAULT false NOT NULL,
    CONSTRAINT class_periods_pkey PRIMARY KEY (id),
    CONSTRAINT class_periods_check CHECK ((end_time > start_time)),
    CONSTRAINT class_periods_check1 CHECK ((((period_type = 'class'::period_type) AND (subject_id IS NOT NULL)) OR ((period_type = ANY (ARRAY['recess'::period_type, 'lunch'::period_type])) AND (subject_id IS NULL) AND (teacher_id IS NULL)))),
    CONSTRAINT class_periods_day_of_week_check CHECK (((day_of_week >= 1) AND (day_of_week <= 7)))
);
ALTER TABLE public.class_periods ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.course_subject_teachers (
    course_id uuid NOT NULL,
    subject_id uuid NOT NULL,
    teacher_id uuid NOT NULL,
    CONSTRAINT course_subject_teachers_pkey PRIMARY KEY (course_id, subject_id)
);
ALTER TABLE public.course_subject_teachers ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.subject_applicability (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    subject_id uuid NOT NULL,
    grade_year smallint NOT NULL,
    specialty_id uuid NOT NULL,
    CONSTRAINT subject_applicability_subject_id_grade_year_specialty_id_key UNIQUE (subject_id, grade_year, specialty_id),
    CONSTRAINT subject_applicability_pkey PRIMARY KEY (id),
    CONSTRAINT subject_applicability_grade_year_check CHECK (((grade_year >= 1) AND (grade_year <= 7)))
);
ALTER TABLE public.subject_applicability ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.subjects (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name text NOT NULL,
    subject_type subject_type NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    short_code text DEFAULT ''::text NOT NULL,
    short_code_auto boolean DEFAULT true NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    CONSTRAINT subjects_name_key UNIQUE (name),
    CONSTRAINT subjects_pkey PRIMARY KEY (id)
);
ALTER TABLE public.subjects ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.teachers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    full_name text NOT NULL,
    email text,
    phone text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    status character varying(30) DEFAULT 'active'::character varying NOT NULL,
    status_reason text,
    return_date date,
    CONSTRAINT teachers_pkey PRIMARY KEY (id)
);
ALTER TABLE public.teachers ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.shift_breaks (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    shift shift_type NOT NULL,
    label text DEFAULT 'Recreo'::text NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    CONSTRAINT shift_breaks_pkey PRIMARY KEY (id),
    CONSTRAINT shift_breaks_check CHECK ((end_time > start_time))
);
ALTER TABLE public.shift_breaks ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.shifts_config (
    shift shift_type NOT NULL,
    label text NOT NULL,
    CONSTRAINT shifts_config_pkey PRIMARY KEY (shift)
);
ALTER TABLE public.shifts_config ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.schedule_exceptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    course_id uuid NOT NULL,
    exception_date date NOT NULL,
    start_time time without time zone,
    end_time time without time zone,
    reason text,
    created_by uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT schedule_exceptions_course_id_exception_date_key UNIQUE (course_id, exception_date),
    CONSTRAINT schedule_exceptions_pkey PRIMARY KEY (id)
);
ALTER TABLE public.schedule_exceptions ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.course_preceptor_temp_assignments (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    course_id uuid NOT NULL,
    shift shift_type NOT NULL,
    preceptor_id uuid NOT NULL,
    start_date date NOT NULL,
    end_date date NOT NULL,
    reason text,
    created_by uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT course_preceptor_temp_assignments_pkey PRIMARY KEY (id),
    CONSTRAINT course_preceptor_temp_assignments_check CHECK ((end_date >= start_date)),
    CONSTRAINT course_preceptor_temp_assignments_check1 CHECK ((end_date <= ((start_date + '1 mon'::interval))::date))
);
ALTER TABLE public.course_preceptor_temp_assignments ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.preceptor_favorites (
    preceptor_id uuid NOT NULL,
    course_id uuid NOT NULL,
    CONSTRAINT preceptor_favorites_pkey PRIMARY KEY (preceptor_id, course_id)
);
ALTER TABLE public.preceptor_favorites ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.repeating_student_links (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    student_id uuid NOT NULL,
    previous_course_id uuid NOT NULL,
    current_course_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT repeating_student_links_student_id_previous_course_id_curre_key UNIQUE (student_id, previous_course_id, current_course_id),
    CONSTRAINT repeating_student_links_pkey PRIMARY KEY (id)
);
ALTER TABLE public.repeating_student_links ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.goose_db_version (
    id integer GENERATED BY DEFAULT AS IDENTITY NOT NULL,
    version_id bigint NOT NULL,
    is_applied boolean NOT NULL,
    tstamp timestamp without time zone DEFAULT now() NOT NULL,
    CONSTRAINT goose_db_version_pkey PRIMARY KEY (id)
);
ALTER TABLE public.goose_db_version ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.class_periods ADD CONSTRAINT class_periods_course_id_fkey FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE;
ALTER TABLE public.class_periods ADD CONSTRAINT class_periods_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES subjects(id);
ALTER TABLE public.class_periods ADD CONSTRAINT class_periods_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES teachers(id);
ALTER TABLE public.class_periods ADD CONSTRAINT class_periods_workshop_group_id_fkey FOREIGN KEY (workshop_group_id) REFERENCES workshop_groups(id) ON DELETE CASCADE;
ALTER TABLE public.course_subject_teachers ADD CONSTRAINT course_subject_teachers_course_id_fkey FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE;
ALTER TABLE public.course_subject_teachers ADD CONSTRAINT course_subject_teachers_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES subjects(id);
ALTER TABLE public.course_subject_teachers ADD CONSTRAINT course_subject_teachers_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES teachers(id);
ALTER TABLE public.subject_applicability ADD CONSTRAINT subject_applicability_specialty_id_fkey FOREIGN KEY (specialty_id) REFERENCES specialties(id);
ALTER TABLE public.subject_applicability ADD CONSTRAINT subject_applicability_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES subjects(id) ON DELETE CASCADE;
ALTER TABLE public.schedule_exceptions ADD CONSTRAINT schedule_exceptions_course_id_fkey FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE;
ALTER TABLE public.schedule_exceptions ADD CONSTRAINT schedule_exceptions_created_by_fkey FOREIGN KEY (created_by) REFERENCES users(id);
ALTER TABLE public.course_preceptor_temp_assignments ADD CONSTRAINT course_preceptor_temp_assignments_course_id_fkey FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE;
ALTER TABLE public.course_preceptor_temp_assignments ADD CONSTRAINT course_preceptor_temp_assignments_created_by_fkey FOREIGN KEY (created_by) REFERENCES users(id);
ALTER TABLE public.course_preceptor_temp_assignments ADD CONSTRAINT course_preceptor_temp_assignments_preceptor_id_fkey FOREIGN KEY (preceptor_id) REFERENCES users(id);
ALTER TABLE public.preceptor_favorites ADD CONSTRAINT preceptor_favorites_course_id_fkey FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE;
ALTER TABLE public.preceptor_favorites ADD CONSTRAINT preceptor_favorites_preceptor_id_fkey FOREIGN KEY (preceptor_id) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE public.repeating_student_links ADD CONSTRAINT repeating_student_links_current_course_id_fkey FOREIGN KEY (current_course_id) REFERENCES courses(id);
ALTER TABLE public.repeating_student_links ADD CONSTRAINT repeating_student_links_previous_course_id_fkey FOREIGN KEY (previous_course_id) REFERENCES courses(id);
ALTER TABLE public.repeating_student_links ADD CONSTRAINT repeating_student_links_student_id_fkey FOREIGN KEY (student_id) REFERENCES students(id) ON DELETE CASCADE;

CREATE UNIQUE INDEX idx_class_periods_workshop_unique ON public.class_periods USING btree (workshop_group_id, day_of_week, shift, period_order) WHERE (workshop_group_id IS NOT NULL);
CREATE UNIQUE INDEX idx_class_periods_curricular_unique ON public.class_periods USING btree (course_id, day_of_week, shift, period_order) WHERE (workshop_group_id IS NULL);
CREATE INDEX idx_class_periods_workshop_group ON public.class_periods USING btree (workshop_group_id);
CREATE INDEX idx_class_periods_course ON public.class_periods USING btree (course_id);
CREATE INDEX idx_course_subject_teachers_course ON public.course_subject_teachers USING btree (course_id);
CREATE INDEX idx_subject_applicability_subject ON public.subject_applicability USING btree (subject_id);
CREATE INDEX idx_subject_applicability_lookup ON public.subject_applicability USING btree (grade_year, specialty_id);
CREATE INDEX idx_shift_breaks_shift ON public.shift_breaks USING btree (shift);

CREATE TRIGGER trg_class_periods_no_shift_break_overlap BEFORE INSERT OR UPDATE ON public.class_periods FOR EACH ROW EXECUTE FUNCTION enforce_class_period_no_shift_break_overlap();
CREATE TRIGGER trg_class_periods_subject_type_context BEFORE INSERT OR UPDATE ON public.class_periods FOR EACH ROW EXECUTE FUNCTION enforce_class_period_subject_type_context();
CREATE TRIGGER trg_class_periods_workshop_group_course BEFORE INSERT OR UPDATE ON public.class_periods FOR EACH ROW EXECUTE FUNCTION enforce_class_period_workshop_group_course();
CREATE TRIGGER trg_course_subject_teachers_applicability BEFORE INSERT OR UPDATE ON public.course_subject_teachers FOR EACH ROW EXECUTE FUNCTION enforce_course_subject_applicability();
CREATE TRIGGER trg_subject_applicability_basic_cycle BEFORE INSERT OR UPDATE ON public.subject_applicability FOR EACH ROW EXECUTE FUNCTION enforce_basic_cycle_specialty_subject();

-- Datos de goose_db_version al momento de la limpieza.
INSERT INTO public.goose_db_version (id, version_id, is_applied, tstamp) VALUES (1, 0, true, '2026-09-13 20:41:06.175263');
INSERT INTO public.goose_db_version (id, version_id, is_applied, tstamp) VALUES (2, 1, true, '2026-09-13 20:41:06.659153');

ALTER TABLE public.school_settings
    ADD COLUMN max_grade_year smallint DEFAULT 7 NOT NULL,
    ADD COLUMN lunch_start time without time zone DEFAULT '11:50:00'::time without time zone NOT NULL,
    ADD COLUMN lunch_start_fifth_module time without time zone DEFAULT '12:50:00'::time without time zone NOT NULL,
    ADD COLUMN lunch_end time without time zone DEFAULT '13:10:00'::time without time zone NOT NULL,
    ADD COLUMN consecutive_absences_alert_threshold smallint DEFAULT 3 NOT NULL,
    ADD COLUMN preceptor_temp_assignment_alert_days smallint DEFAULT 2 NOT NULL,
    ADD COLUMN schedule_exception_alert_days smallint DEFAULT 2 NOT NULL;
UPDATE public.school_settings SET max_grade_year=7, lunch_start='11:50:00', lunch_start_fifth_module='12:50:00', lunch_end='13:10:00', consecutive_absences_alert_threshold=3, preceptor_temp_assignment_alert_days=2, schedule_exception_alert_days=2;
ALTER TABLE public.school_settings ADD CONSTRAINT ck_school_settings_lunch_fifth_order CHECK ((lunch_start_fifth_module < lunch_end));
ALTER TABLE public.school_settings ADD CONSTRAINT ck_school_settings_lunch_order CHECK ((lunch_start < lunch_end));
ALTER TABLE public.school_settings ADD CONSTRAINT school_settings_consecutive_absences_alert_threshold_check CHECK ((consecutive_absences_alert_threshold > 0));
ALTER TABLE public.school_settings ADD CONSTRAINT school_settings_max_grade_year_check CHECK (((max_grade_year >= 1) AND (max_grade_year <= 7)));
ALTER TABLE public.school_settings ADD CONSTRAINT school_settings_preceptor_temp_assignment_alert_days_check CHECK ((preceptor_temp_assignment_alert_days >= 0));
ALTER TABLE public.school_settings ADD CONSTRAINT school_settings_schedule_exception_alert_days_check CHECK ((schedule_exception_alert_days >= 0));

ALTER TABLE public.users ADD COLUMN created_by uuid;
ALTER TABLE public.users ADD CONSTRAINT users_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.users(id);

ALTER TABLE public.attendance_records ADD COLUMN synced_at timestamp with time zone DEFAULT now() NOT NULL;
UPDATE public.attendance_records SET synced_at = created_at;

CREATE INDEX idx_nfc_bracelets_student ON public.nfc_bracelets USING btree (student_id);
CREATE INDEX idx_students_active ON public.students USING btree (is_active);

DELETE FROM public.aam_schema_migrations WHERE version = '20261129_01_limpieza_esquema';
