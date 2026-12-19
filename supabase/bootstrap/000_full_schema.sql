-- ============================================================================
-- ApexCare AI / Sentinel Shield — full database bootstrap
-- Generated 2026-12-19 from supabase/migrations + drizzle/migrations.
-- Run this once in the Supabase SQL Editor on a fresh project.
-- Safe to re-run only if the schema is empty; it creates all tables, RLS
-- policies, RPCs and seed rows. It does not drop existing data.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260506103049_f5964986-dbbd-444d-a492-4988979b0f00.sql
-- ---------------------------------------------------------------------------

-- Roles
CREATE TYPE public.app_role AS ENUM ('patient','provider','admin');

CREATE TABLE public.user_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role public.app_role NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, role)
);
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.has_role(_user_id uuid, _role public.app_role)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$ SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role) $$;

CREATE POLICY "users see own roles" ON public.user_roles
  FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "admins see all roles" ON public.user_roles
  FOR SELECT TO authenticated USING (public.has_role(auth.uid(),'admin'));
CREATE POLICY "admins manage roles" ON public.user_roles
  FOR ALL TO authenticated USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));

-- Profiles
CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text,
  email text,
  phone text,
  date_of_birth date,
  avatar_url text,
  insurance_provider text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "users view own profile" ON public.profiles FOR SELECT TO authenticated USING (id = auth.uid());
CREATE POLICY "users update own profile" ON public.profiles FOR UPDATE TO authenticated USING (id = auth.uid());
CREATE POLICY "users insert own profile" ON public.profiles FOR INSERT TO authenticated WITH CHECK (id = auth.uid());
CREATE POLICY "admins view all profiles" ON public.profiles FOR SELECT TO authenticated USING (public.has_role(auth.uid(),'admin'));
CREATE POLICY "providers view patient profiles" ON public.profiles FOR SELECT TO authenticated USING (public.has_role(auth.uid(),'provider'));

-- Providers
CREATE TABLE public.providers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid UNIQUE REFERENCES auth.users(id) ON DELETE SET NULL,
  display_name text NOT NULL,
  specialty text NOT NULL,
  bio text,
  photo_url text,
  location text,
  rating numeric(2,1) DEFAULT 4.8,
  years_experience int DEFAULT 5,
  accepts_insurance boolean DEFAULT true,
  telemedicine_enabled boolean DEFAULT true,
  is_active boolean DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.providers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "anyone views active providers" ON public.providers FOR SELECT USING (is_active = true);
CREATE POLICY "providers update self" ON public.providers FOR UPDATE TO authenticated USING (user_id = auth.uid());
CREATE POLICY "admins manage providers" ON public.providers FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));

-- Provider availability (weekly recurring)
CREATE TABLE public.provider_availability (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id uuid NOT NULL REFERENCES public.providers(id) ON DELETE CASCADE,
  weekday smallint NOT NULL CHECK (weekday BETWEEN 0 AND 6),
  start_time time NOT NULL,
  end_time time NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.provider_availability ENABLE ROW LEVEL SECURITY;
CREATE POLICY "anyone views availability" ON public.provider_availability FOR SELECT USING (true);
CREATE POLICY "provider manages own availability" ON public.provider_availability FOR ALL TO authenticated
  USING (EXISTS (SELECT 1 FROM public.providers p WHERE p.id = provider_id AND p.user_id = auth.uid()))
  WITH CHECK (EXISTS (SELECT 1 FROM public.providers p WHERE p.id = provider_id AND p.user_id = auth.uid()));
CREATE POLICY "admins manage availability" ON public.provider_availability FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));

-- Appointments
CREATE TYPE public.appointment_status AS ENUM ('scheduled','confirmed','in_progress','completed','cancelled','no_show');
CREATE TYPE public.appointment_channel AS ENUM ('in_person','telemedicine');

CREATE TABLE public.appointments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  patient_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  provider_id uuid NOT NULL REFERENCES public.providers(id) ON DELETE RESTRICT,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  status public.appointment_status NOT NULL DEFAULT 'scheduled',
  channel public.appointment_channel NOT NULL DEFAULT 'in_person',
  reason text,
  ai_summary text,
  no_show_risk numeric(3,2) DEFAULT 0.10,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.appointments ENABLE ROW LEVEL SECURITY;
CREATE INDEX ON public.appointments (patient_id);
CREATE INDEX ON public.appointments (provider_id);
CREATE INDEX ON public.appointments (starts_at);

CREATE POLICY "patient sees own appts" ON public.appointments FOR SELECT TO authenticated USING (patient_id = auth.uid());
CREATE POLICY "patient creates own appts" ON public.appointments FOR INSERT TO authenticated WITH CHECK (patient_id = auth.uid());
CREATE POLICY "patient updates own appts" ON public.appointments FOR UPDATE TO authenticated USING (patient_id = auth.uid());
CREATE POLICY "provider sees assigned appts" ON public.appointments FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.providers p WHERE p.id = provider_id AND p.user_id = auth.uid()));
CREATE POLICY "provider updates assigned appts" ON public.appointments FOR UPDATE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.providers p WHERE p.id = provider_id AND p.user_id = auth.uid()));
CREATE POLICY "admins all appts" ON public.appointments FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));

-- Audit events
CREATE TABLE public.audit_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid,
  action text NOT NULL,
  entity text NOT NULL,
  entity_id uuid,
  meta jsonb DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.audit_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY "admins view audit" ON public.audit_events FOR SELECT TO authenticated USING (public.has_role(auth.uid(),'admin'));

-- updated_at trigger
CREATE OR REPLACE FUNCTION public.tg_set_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END $$;
CREATE TRIGGER profiles_updated BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();
CREATE TRIGGER appointments_updated BEFORE UPDATE ON public.appointments FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();

-- Auto profile + default patient role on signup
CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, email)
  VALUES (NEW.id, COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email,'@',1)), NEW.email);
  INSERT INTO public.user_roles (user_id, role) VALUES (NEW.id, 'patient');
  RETURN NEW;
END $$;

CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260506103114_91bd2444-608d-48c0-a3d9-5bf278dbf6d8.sql
-- ---------------------------------------------------------------------------

ALTER FUNCTION public.tg_set_updated_at() SET search_path = public;
REVOKE EXECUTE ON FUNCTION public.tg_set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.has_role(uuid, public.app_role) FROM PUBLIC, anon;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260506103136_e0802302-50a5-4ac0-a8dd-bcbee62ee7b8.sql
-- ---------------------------------------------------------------------------
GRANT EXECUTE ON FUNCTION public.has_role(uuid, public.app_role) TO authenticated;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260506104906_57cd0249-affc-46f0-ad05-3f6a1674ecf8.sql
-- ---------------------------------------------------------------------------

-- role_requests table
CREATE TYPE public.role_request_status AS ENUM ('pending','approved','denied');

CREATE TABLE public.role_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  requested_role public.app_role NOT NULL,
  justification text,
  status public.role_request_status NOT NULL DEFAULT 'pending',
  decided_by uuid,
  decided_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX role_requests_one_pending
  ON public.role_requests(user_id, requested_role)
  WHERE status = 'pending';

ALTER TABLE public.role_requests ENABLE ROW LEVEL SECURITY;

CREATE POLICY "users insert own role request"
  ON public.role_requests FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

CREATE POLICY "users see own role requests"
  ON public.role_requests FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE POLICY "admins manage role requests"
  ON public.role_requests FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin'))
  WITH CHECK (public.has_role(auth.uid(),'admin'));

-- bootstrap first admin (only when zero admins exist)
CREATE OR REPLACE FUNCTION public.bootstrap_first_admin(_user_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  admin_count int;
BEGIN
  SELECT count(*) INTO admin_count FROM public.user_roles WHERE role = 'admin';
  IF admin_count > 0 THEN
    RETURN false;
  END IF;
  INSERT INTO public.user_roles (user_id, role)
  VALUES (_user_id, 'admin')
  ON CONFLICT (user_id, role) DO NOTHING;
  INSERT INTO public.audit_events (actor_id, action, entity, entity_id, meta)
  VALUES (_user_id, 'role.bootstrap_admin', 'user_roles', _user_id, jsonb_build_object('role','admin'));
  RETURN true;
END $$;

-- count admins (for UI gating)
CREATE OR REPLACE FUNCTION public.admin_count()
RETURNS integer
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$ SELECT count(*)::int FROM public.user_roles WHERE role = 'admin' $$;

-- grant_role: admin-only
CREATE OR REPLACE FUNCTION public.grant_role(_target uuid, _role public.app_role)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.has_role(auth.uid(),'admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  INSERT INTO public.user_roles (user_id, role)
  VALUES (_target, _role)
  ON CONFLICT (user_id, role) DO NOTHING;
  INSERT INTO public.audit_events (actor_id, action, entity, entity_id, meta)
  VALUES (auth.uid(), 'role.grant', 'user_roles', _target, jsonb_build_object('role',_role));
  RETURN true;
END $$;

-- revoke_role: admin-only, blocks removing last admin
CREATE OR REPLACE FUNCTION public.revoke_role(_target uuid, _role public.app_role)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE remaining int;
BEGIN
  IF NOT public.has_role(auth.uid(),'admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  IF _role = 'admin' THEN
    SELECT count(*) INTO remaining FROM public.user_roles WHERE role='admin' AND user_id <> _target;
    IF remaining < 1 THEN
      RAISE EXCEPTION 'cannot remove last admin';
    END IF;
  END IF;
  DELETE FROM public.user_roles WHERE user_id = _target AND role = _role;
  INSERT INTO public.audit_events (actor_id, action, entity, entity_id, meta)
  VALUES (auth.uid(), 'role.revoke', 'user_roles', _target, jsonb_build_object('role',_role));
  RETURN true;
END $$;

-- decide_role_request: admin-only, also grants role on approve
CREATE OR REPLACE FUNCTION public.decide_role_request(_request_id uuid, _approve boolean)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE r public.role_requests;
BEGIN
  IF NOT public.has_role(auth.uid(),'admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  SELECT * INTO r FROM public.role_requests WHERE id = _request_id FOR UPDATE;
  IF NOT FOUND OR r.status <> 'pending' THEN
    RAISE EXCEPTION 'invalid request';
  END IF;
  UPDATE public.role_requests
    SET status = CASE WHEN _approve THEN 'approved'::role_request_status ELSE 'denied'::role_request_status END,
        decided_by = auth.uid(), decided_at = now()
    WHERE id = _request_id;
  IF _approve THEN
    INSERT INTO public.user_roles (user_id, role) VALUES (r.user_id, r.requested_role)
      ON CONFLICT (user_id, role) DO NOTHING;
  END IF;
  INSERT INTO public.audit_events (actor_id, action, entity, entity_id, meta)
  VALUES (auth.uid(),
          CASE WHEN _approve THEN 'role_request.approved' ELSE 'role_request.denied' END,
          'role_requests', _request_id,
          jsonb_build_object('role', r.requested_role, 'user_id', r.user_id));
  RETURN true;
END $$;

-- log_audit: callable by any authenticated user, sets actor_id = auth.uid()
CREATE OR REPLACE FUNCTION public.log_audit(_action text, _entity text, _entity_id uuid, _meta jsonb)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE new_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'unauthenticated';
  END IF;
  INSERT INTO public.audit_events (actor_id, action, entity, entity_id, meta)
  VALUES (auth.uid(), _action, _entity, _entity_id, COALESCE(_meta,'{}'::jsonb))
  RETURNING id INTO new_id;
  RETURN new_id;
END $$;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260506104932_6f0ca9f2-8e8f-4b76-aa6b-afb0e76a08ac.sql
-- ---------------------------------------------------------------------------

REVOKE EXECUTE ON FUNCTION public.bootstrap_first_admin(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.admin_count() FROM anon;
REVOKE EXECUTE ON FUNCTION public.grant_role(uuid, public.app_role) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.revoke_role(uuid, public.app_role) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.decide_role_request(uuid, boolean) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.log_audit(text, text, uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.bootstrap_first_admin(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_count() TO authenticated;
GRANT EXECUTE ON FUNCTION public.log_audit(text, text, uuid, jsonb) TO authenticated;
-- grant_role / revoke_role / decide_role_request: only callable via service role from server fns

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260507130925_71ba4771-1f7a-4a25-9f11-ca7418bc3ad3.sql
-- ---------------------------------------------------------------------------

-- Slot holds
CREATE TABLE public.slot_holds (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_id uuid NOT NULL,
  patient_id uuid NOT NULL,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_slot_holds_provider_range ON public.slot_holds (provider_id, starts_at, ends_at);
CREATE INDEX idx_slot_holds_expires ON public.slot_holds (expires_at);

ALTER TABLE public.slot_holds ENABLE ROW LEVEL SECURITY;

CREATE POLICY "patients see own holds" ON public.slot_holds
  FOR SELECT TO authenticated USING (patient_id = auth.uid());
CREATE POLICY "providers see own holds" ON public.slot_holds
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.providers p WHERE p.id = slot_holds.provider_id AND p.user_id = auth.uid())
  );
CREATE POLICY "admins all holds" ON public.slot_holds
  FOR ALL TO authenticated USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));

-- Cleanup expired
CREATE OR REPLACE FUNCTION public.cleanup_expired_holds()
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  DELETE FROM public.slot_holds WHERE expires_at < now();
$$;

-- Acquire hold
CREATE OR REPLACE FUNCTION public.acquire_slot_hold(
  _provider_id uuid, _starts_at timestamptz, _ends_at timestamptz, _ttl_seconds int DEFAULT 180
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  new_id uuid;
  new_exp timestamptz;
  conflict_count int;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'unauthenticated'; END IF;
  IF _ends_at <= _starts_at THEN RAISE EXCEPTION 'invalid range'; END IF;

  PERFORM public.cleanup_expired_holds();
  PERFORM pg_advisory_xact_lock(hashtext(_provider_id::text));

  SELECT count(*) INTO conflict_count FROM public.appointments a
    WHERE a.provider_id = _provider_id
      AND a.status IN ('scheduled','in_progress')
      AND tstzrange(a.starts_at, a.ends_at, '[)') && tstzrange(_starts_at, _ends_at, '[)');
  IF conflict_count > 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'appointment_conflict');
  END IF;

  SELECT count(*) INTO conflict_count FROM public.slot_holds h
    WHERE h.provider_id = _provider_id
      AND h.expires_at > now()
      AND h.patient_id <> auth.uid()
      AND tstzrange(h.starts_at, h.ends_at, '[)') && tstzrange(_starts_at, _ends_at, '[)');
  IF conflict_count > 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'hold_conflict');
  END IF;

  -- Replace any existing hold by same patient on same provider range
  DELETE FROM public.slot_holds WHERE patient_id = auth.uid() AND provider_id = _provider_id;

  new_exp := now() + make_interval(secs => _ttl_seconds);
  INSERT INTO public.slot_holds (provider_id, patient_id, starts_at, ends_at, expires_at)
  VALUES (_provider_id, auth.uid(), _starts_at, _ends_at, new_exp)
  RETURNING id INTO new_id;

  INSERT INTO public.audit_events (actor_id, action, entity, entity_id, meta)
  VALUES (auth.uid(), 'hold.acquired', 'slot_holds', new_id,
          jsonb_build_object('provider_id', _provider_id, 'starts_at', _starts_at, 'ends_at', _ends_at));

  RETURN jsonb_build_object('ok', true, 'hold_id', new_id, 'expires_at', new_exp);
END $$;

CREATE OR REPLACE FUNCTION public.release_slot_hold(_hold_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE deleted int;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'unauthenticated'; END IF;
  DELETE FROM public.slot_holds WHERE id = _hold_id AND patient_id = auth.uid();
  GET DIAGNOSTICS deleted = ROW_COUNT;
  RETURN deleted > 0;
END $$;

REVOKE ALL ON FUNCTION public.acquire_slot_hold(uuid, timestamptz, timestamptz, int) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.release_slot_hold(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.cleanup_expired_holds() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.acquire_slot_hold(uuid, timestamptz, timestamptz, int) TO authenticated;
GRANT EXECUTE ON FUNCTION public.release_slot_hold(uuid) TO authenticated;

-- SMS opt-in on profiles
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS phone_e164 text,
  ADD COLUMN IF NOT EXISTS sms_opt_in boolean NOT NULL DEFAULT false;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260508114509_84cd2a42-8aec-42b4-ab18-5419a9e0e26d.sql
-- ---------------------------------------------------------------------------
-- 1) Tighten EXECUTE permissions on every SECURITY DEFINER function.
-- Default Postgres grants EXECUTE to PUBLIC; we revoke and re-grant explicitly.

-- Helpers callable by any authenticated user
REVOKE ALL ON FUNCTION public.has_role(uuid, public.app_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_role(uuid, public.app_role) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.admin_count() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_count() TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.log_audit(text, text, uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.log_audit(text, text, uuid, jsonb) TO authenticated, service_role;

-- Slot holds: only authenticated patients
REVOKE ALL ON FUNCTION public.acquire_slot_hold(uuid, timestamptz, timestamptz, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.acquire_slot_hold(uuid, timestamptz, timestamptz, integer) TO authenticated;

REVOKE ALL ON FUNCTION public.release_slot_hold(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.release_slot_hold(uuid) TO authenticated;

-- Maintenance: service-role / cron only, never end-users
REVOKE ALL ON FUNCTION public.cleanup_expired_holds() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_holds() TO service_role;

-- Bootstrap admin: signed-in only (function itself enforces "only when no admins exist")
REVOKE ALL ON FUNCTION public.bootstrap_first_admin(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.bootstrap_first_admin(uuid) TO authenticated;

-- Role management: signed-in only (function enforces admin role check internally)
REVOKE ALL ON FUNCTION public.grant_role(uuid, public.app_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.grant_role(uuid, public.app_role) TO authenticated;

REVOKE ALL ON FUNCTION public.revoke_role(uuid, public.app_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.revoke_role(uuid, public.app_role) TO authenticated;

REVOKE ALL ON FUNCTION public.decide_role_request(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_role_request(uuid, boolean) TO authenticated;

-- Trigger fns: keep restricted; auth schema invokes via owner
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tg_set_updated_at() FROM PUBLIC, anon, authenticated;

-- 2) Performance index for the cleanup hot path
CREATE INDEX IF NOT EXISTS idx_slot_holds_provider_expires
  ON public.slot_holds (provider_id, expires_at);

-- 3) Schedule cleanup_expired_holds via pg_cron (every minute)

DO $cron_setup$
BEGIN
  BEGIN
    CREATE EXTENSION IF NOT EXISTS pg_cron;
  EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'pg_cron not available; skipping hold cleanup schedule: %', SQLERRM;
  END;
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'cleanup-expired-slot-holds') THEN
      PERFORM cron.unschedule('cleanup-expired-slot-holds');
    END IF;
    PERFORM cron.schedule(
      'cleanup-expired-slot-holds',
      '* * * * *',
      $cron_cmd$ SELECT public.cleanup_expired_holds(); $cron_cmd$
    );
  END IF;
END $cron_setup$;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260509092608_f42f09f5-9051-4173-8cc3-e960400ad61b.sql
-- ---------------------------------------------------------------------------

-- Enums
DO $$ BEGIN
  CREATE TYPE public.facility_type AS ENUM ('clinic','hospital','pharmacy','urgent_care','lab','community_center');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE public.chw_task_type AS ENUM ('home_visit','medication_check','wellness_call','transport','education','triage_followup');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE public.chw_priority AS ENUM ('low','normal','high','urgent');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE public.chw_assignment_status AS ENUM ('pending','accepted','in_progress','completed','cancelled','escalated');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ===== Geo-Intelligence =====
CREATE TABLE IF NOT EXISTS public.care_facilities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  facility_type public.facility_type NOT NULL DEFAULT 'clinic',
  latitude double precision NOT NULL,
  longitude double precision NOT NULL,
  address text,
  phone text,
  hours text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_care_facilities_geo ON public.care_facilities (latitude, longitude);

CREATE TABLE IF NOT EXISTS public.service_areas (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  center_lat double precision NOT NULL,
  center_lng double precision NOT NULL,
  radius_km numeric NOT NULL DEFAULT 10,
  population_estimate integer,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.travel_time_cache (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  origin_lat double precision NOT NULL,
  origin_lng double precision NOT NULL,
  dest_lat double precision NOT NULL,
  dest_lng double precision NOT NULL,
  mode text NOT NULL DEFAULT 'driving',
  provider text NOT NULL DEFAULT 'stub',
  duration_seconds integer NOT NULL,
  distance_meters integer NOT NULL,
  computed_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_travel_cache_lookup ON public.travel_time_cache (origin_lat, origin_lng, dest_lat, dest_lng, mode, provider);

ALTER TABLE public.care_facilities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.service_areas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.travel_time_cache ENABLE ROW LEVEL SECURITY;

CREATE POLICY "anyone reads facilities" ON public.care_facilities FOR SELECT TO anon, authenticated USING (is_active);
CREATE POLICY "admins manage facilities" ON public.care_facilities FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));

CREATE POLICY "anyone reads areas" ON public.service_areas FOR SELECT TO anon, authenticated USING (is_active);
CREATE POLICY "admins manage areas" ON public.service_areas FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));

CREATE POLICY "auth reads travel cache" ON public.travel_time_cache FOR SELECT TO authenticated USING (true);
-- Only service_role writes travel_time_cache (no insert/update/delete policies for authenticated)

-- ===== CHW Mesh =====
CREATE TABLE IF NOT EXISTS public.chw_workers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE,
  display_name text NOT NULL,
  languages text[] NOT NULL DEFAULT ARRAY['en']::text[],
  skills text[] NOT NULL DEFAULT ARRAY[]::text[],
  base_lat double precision,
  base_lng double precision,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.chw_assignments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chw_id uuid REFERENCES public.chw_workers(id) ON DELETE SET NULL,
  patient_id uuid NOT NULL,
  task_type public.chw_task_type NOT NULL DEFAULT 'wellness_call',
  priority public.chw_priority NOT NULL DEFAULT 'normal',
  status public.chw_assignment_status NOT NULL DEFAULT 'pending',
  due_at timestamptz NOT NULL DEFAULT now() + interval '24 hours',
  notes text,
  patient_lat double precision,
  patient_lng double precision,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_chw_assign_status ON public.chw_assignments (status, due_at);
CREATE INDEX IF NOT EXISTS idx_chw_assign_chw ON public.chw_assignments (chw_id);

CREATE TABLE IF NOT EXISTS public.chw_check_ins (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  assignment_id uuid NOT NULL REFERENCES public.chw_assignments(id) ON DELETE CASCADE,
  chw_id uuid NOT NULL REFERENCES public.chw_workers(id) ON DELETE CASCADE,
  status public.chw_assignment_status NOT NULL,
  notes text,
  geo_lat double precision,
  geo_lng double precision,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.chw_workers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chw_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chw_check_ins ENABLE ROW LEVEL SECURITY;

-- chw_workers
CREATE POLICY "admins manage chw workers" ON public.chw_workers FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));
CREATE POLICY "chw sees own row" ON public.chw_workers FOR SELECT TO authenticated USING (user_id = auth.uid());
CREATE POLICY "chw updates own row" ON public.chw_workers FOR UPDATE TO authenticated USING (user_id = auth.uid());
CREATE POLICY "providers read chw" ON public.chw_workers FOR SELECT TO authenticated USING (public.has_role(auth.uid(),'provider'));

-- chw_assignments
CREATE POLICY "admins manage assignments" ON public.chw_assignments FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));
CREATE POLICY "chw sees own assignments" ON public.chw_assignments FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.chw_workers w WHERE w.id = chw_assignments.chw_id AND w.user_id = auth.uid()));
CREATE POLICY "chw updates own assignments" ON public.chw_assignments FOR UPDATE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.chw_workers w WHERE w.id = chw_assignments.chw_id AND w.user_id = auth.uid()));
CREATE POLICY "providers read assignments" ON public.chw_assignments FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(),'provider'));
CREATE POLICY "patients see own assignments" ON public.chw_assignments FOR SELECT TO authenticated
  USING (patient_id = auth.uid());

-- chw_check_ins
CREATE POLICY "admins manage checkins" ON public.chw_check_ins FOR ALL TO authenticated
  USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));
CREATE POLICY "chw inserts own checkins" ON public.chw_check_ins FOR INSERT TO authenticated
  WITH CHECK (EXISTS (SELECT 1 FROM public.chw_workers w WHERE w.id = chw_check_ins.chw_id AND w.user_id = auth.uid()));
CREATE POLICY "chw sees own checkins" ON public.chw_check_ins FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.chw_workers w WHERE w.id = chw_check_ins.chw_id AND w.user_id = auth.uid()));
CREATE POLICY "providers read checkins" ON public.chw_check_ins FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(),'provider'));

-- updated_at triggers
DROP TRIGGER IF EXISTS trg_care_facilities_updated ON public.care_facilities;
CREATE TRIGGER trg_care_facilities_updated BEFORE UPDATE ON public.care_facilities
  FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();

DROP TRIGGER IF EXISTS trg_chw_assign_updated ON public.chw_assignments;
CREATE TRIGGER trg_chw_assign_updated BEFORE UPDATE ON public.chw_assignments
  FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();

-- Seed a few demo facilities so the Geo layer renders meaningful data
INSERT INTO public.care_facilities (name, facility_type, latitude, longitude, address, phone) VALUES
  ('Downtown Community Clinic','clinic',40.7128,-74.0060,'123 Main St, New York, NY','+1-212-555-0100'),
  ('Riverside General Hospital','hospital',40.7589,-73.9851,'456 River Ave, New York, NY','+1-212-555-0200'),
  ('Northside Pharmacy','pharmacy',40.7831,-73.9712,'789 Park Blvd, New York, NY','+1-212-555-0300')
ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260602063251_54f15adc-8286-4f2e-a58d-2dd4adb7defd.sql
-- ---------------------------------------------------------------------------

CREATE TABLE public.email_settings (
  id int PRIMARY KEY DEFAULT 1,
  delivery_mode text NOT NULL DEFAULT 'sandbox' CHECK (delivery_mode IN ('sandbox','live')),
  sender_domain text,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT email_settings_singleton CHECK (id = 1)
);
GRANT SELECT ON public.email_settings TO authenticated;
GRANT ALL ON public.email_settings TO service_role;
ALTER TABLE public.email_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins view email settings" ON public.email_settings FOR SELECT TO authenticated USING (public.has_role(auth.uid(),'admin'));
INSERT INTO public.email_settings (id) VALUES (1) ON CONFLICT DO NOTHING;

CREATE TABLE public.seo_settings (
  id int PRIMARY KEY DEFAULT 1,
  gsc_meta_token text,
  gsc_site_url text,
  gsc_verified_at timestamptz,
  gsc_sitemap_submitted_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT seo_settings_singleton CHECK (id = 1)
);
GRANT SELECT ON public.seo_settings TO anon, authenticated;
GRANT ALL ON public.seo_settings TO service_role;
ALTER TABLE public.seo_settings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Anyone can read seo settings (token is public meta tag)" ON public.seo_settings FOR SELECT USING (true);
INSERT INTO public.seo_settings (id) VALUES (1) ON CONFLICT DO NOTHING;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260604053629_06397b6e-25e4-4d9f-a6a0-4fff291449e7.sql
-- ---------------------------------------------------------------------------

CREATE TABLE public.gsc_republish_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind text NOT NULL,
  status text NOT NULL,
  http_status integer,
  error_message text,
  duration_ms integer,
  site_url text,
  actor_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.gsc_republish_log TO authenticated;
GRANT ALL ON public.gsc_republish_log TO service_role;
ALTER TABLE public.gsc_republish_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY "admins read gsc history"
  ON public.gsc_republish_log FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

CREATE TABLE public.seo_audit_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  started_at timestamptz NOT NULL,
  finished_at timestamptz NOT NULL,
  duration_ms integer NOT NULL,
  summary jsonb NOT NULL,
  checks jsonb NOT NULL,
  actor_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.seo_audit_runs TO authenticated;
GRANT ALL ON public.seo_audit_runs TO service_role;
ALTER TABLE public.seo_audit_runs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "admins read seo runs"
  ON public.seo_audit_runs FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

ALTER TABLE public.email_settings
  ADD COLUMN IF NOT EXISTS last_dns_check_at timestamptz,
  ADD COLUMN IF NOT EXISTS live_since_at timestamptz;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260611180203_4489ff81-d0b0-4768-93d8-fc79d3840ef8.sql
-- ---------------------------------------------------------------------------

ALTER TABLE public.chw_assignments
  ADD COLUMN IF NOT EXISTS retry_count integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS last_error text,
  ADD COLUMN IF NOT EXISTS last_error_at timestamptz;

ALTER TABLE public.gsc_republish_log
  ADD COLUMN IF NOT EXISTS attempt_number integer NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS error_code text,
  ADD COLUMN IF NOT EXISTS error_reason text;

DO $pub_add$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'chw_assignments') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.chw_assignments;
  END IF;
END $pub_add$;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260612100944_38d37b52-73bb-4601-b793-9a685ead3fa8.sql
-- ---------------------------------------------------------------------------

-- 1) profiles: scope provider read to their own patients
DROP POLICY IF EXISTS "providers view patient profiles" ON public.profiles;
CREATE POLICY "providers view their patients profiles" ON public.profiles
  FOR SELECT TO authenticated
  USING (
    has_role(auth.uid(), 'provider'::app_role)
    AND EXISTS (
      SELECT 1 FROM public.appointments a
      JOIN public.providers p ON p.id = a.provider_id
      WHERE p.user_id = auth.uid() AND a.patient_id = profiles.id
    )
  );

-- 2) chw_assignments: scope provider read to their patients
DROP POLICY IF EXISTS "providers read assignments" ON public.chw_assignments;
CREATE POLICY "providers read assignments for their patients" ON public.chw_assignments
  FOR SELECT TO authenticated
  USING (
    has_role(auth.uid(), 'provider'::app_role)
    AND EXISTS (
      SELECT 1 FROM public.appointments a
      JOIN public.providers p ON p.id = a.provider_id
      WHERE p.user_id = auth.uid() AND a.patient_id = chw_assignments.patient_id
    )
  );

-- 3) chw_check_ins: scope provider read to check-ins for their patients
DROP POLICY IF EXISTS "providers read checkins" ON public.chw_check_ins;
CREATE POLICY "providers read checkins for their patients" ON public.chw_check_ins
  FOR SELECT TO authenticated
  USING (
    has_role(auth.uid(), 'provider'::app_role)
    AND EXISTS (
      SELECT 1
      FROM public.chw_assignments ca
      JOIN public.appointments a ON a.patient_id = ca.patient_id
      JOIN public.providers p ON p.id = a.provider_id
      WHERE ca.id = chw_check_ins.assignment_id AND p.user_id = auth.uid()
    )
  );

-- 4) chw_workers: scope provider read to workers assigned to their patients
DROP POLICY IF EXISTS "providers read chw" ON public.chw_workers;
CREATE POLICY "providers read chw for their patients" ON public.chw_workers
  FOR SELECT TO authenticated
  USING (
    has_role(auth.uid(), 'provider'::app_role)
    AND EXISTS (
      SELECT 1
      FROM public.chw_assignments ca
      JOIN public.appointments a ON a.patient_id = ca.patient_id
      JOIN public.providers p ON p.id = a.provider_id
      WHERE ca.chw_id = chw_workers.id AND p.user_id = auth.uid()
    )
  );

-- 5) seo_settings: remove public read, restrict to admins only
DROP POLICY IF EXISTS "Anyone can read seo settings (token is public meta tag)" ON public.seo_settings;
CREATE POLICY "admins read seo settings" ON public.seo_settings
  FOR SELECT TO authenticated
  USING (has_role(auth.uid(), 'admin'::app_role));

-- 6) Remove chw_assignments from realtime publication to block unauthorized channel subscriptions
DO $pub_drop$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'chw_assignments') THEN
    ALTER PUBLICATION supabase_realtime DROP TABLE public.chw_assignments;
  END IF;
END $pub_drop$;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260703173239_ecb15580-ca40-46f5-86a6-efaec99b4fa4.sql
-- ---------------------------------------------------------------------------

-- Security findings tracker
CREATE TABLE public.security_findings (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  scanner_name TEXT NOT NULL,
  internal_id TEXT NOT NULL,
  title TEXT NOT NULL,
  severity TEXT NOT NULL CHECK (severity IN ('error','warn','info')),
  resource TEXT,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','fixed','ignored')),
  rationale TEXT,
  first_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (scanner_name, internal_id)
);
GRANT SELECT ON public.security_findings TO authenticated;
GRANT ALL ON public.security_findings TO service_role;
ALTER TABLE public.security_findings ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins read security findings" ON public.security_findings
  FOR SELECT TO authenticated USING (public.has_role(auth.uid(),'admin'));

CREATE TRIGGER trg_security_findings_updated
  BEFORE UPDATE ON public.security_findings
  FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();

-- CHW re-queue audit log
CREATE TABLE public.chw_requeue_log (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  assignment_id UUID NOT NULL REFERENCES public.chw_assignments(id) ON DELETE CASCADE,
  previous_status TEXT NOT NULL,
  retry_count INT NOT NULL,
  actor_id UUID NOT NULL,
  scope TEXT NOT NULL DEFAULT 'single',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT ON public.chw_requeue_log TO authenticated;
GRANT ALL ON public.chw_requeue_log TO service_role;
ALTER TABLE public.chw_requeue_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins read requeue log" ON public.chw_requeue_log
  FOR SELECT TO authenticated USING (public.has_role(auth.uid(),'admin'));

CREATE INDEX idx_chw_requeue_log_assignment ON public.chw_requeue_log(assignment_id, created_at DESC);

-- Seed accepted-risk findings
INSERT INTO public.security_findings (scanner_name, internal_id, title, severity, resource, status, rationale) VALUES
  ('supabase_lov','care_facilities_phone_public','Care facility phone numbers publicly exposed','warn','public.care_facilities','ignored','Intentional: public-facing clinic directory number. See docs/security/accepted-risks.md §1.'),
  ('supabase','SUPA_authenticated_security_definer_function_executable','Signed-in users can execute SECURITY DEFINER functions','warn','public.has_role, acquire_slot_hold, ...','ignored','All functions self-authorize. Revoking EXECUTE would break RLS evaluation. See docs/security/accepted-risks.md §2.')
ON CONFLICT (scanner_name, internal_id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260704093221_fd71fcc9-6562-48e9-ac0f-c957fe27f774.sql
-- ---------------------------------------------------------------------------

CREATE TABLE public.security_sync_attempts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  received_at timestamptz NOT NULL DEFAULT now(),
  source_ip text,
  nonce text,
  signature_valid boolean NOT NULL,
  payload_bytes int,
  finding_count int,
  status text NOT NULL CHECK (status IN
    ('accepted','invalid_signature','invalid_payload','replay','disabled','write_failed')),
  error text,
  duration_ms int
);

GRANT SELECT, INSERT ON public.security_sync_attempts TO service_role;

ALTER TABLE public.security_sync_attempts ENABLE ROW LEVEL SECURITY;

CREATE POLICY "admins read sync attempts"
  ON public.security_sync_attempts FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

CREATE INDEX security_sync_attempts_received_idx
  ON public.security_sync_attempts (received_at DESC);

CREATE UNIQUE INDEX security_sync_attempts_nonce_key
  ON public.security_sync_attempts (nonce) WHERE nonce IS NOT NULL;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260706044456_ed11dbd2-0df4-4741-95bd-df8b9f81385c.sql
-- ---------------------------------------------------------------------------
-- Tighten provider_availability public read to only active providers
DROP POLICY IF EXISTS "anyone views availability" ON public.provider_availability;
CREATE POLICY "anyone views availability of active providers"
  ON public.provider_availability
  FOR SELECT
  TO public
  USING (EXISTS (SELECT 1 FROM public.providers p WHERE p.id = provider_availability.provider_id AND p.is_active = true));

-- Restrict travel_time_cache reads to admins (server code uses service role and bypasses RLS)
DROP POLICY IF EXISTS "auth reads travel cache" ON public.travel_time_cache;
CREATE POLICY "admins read travel cache"
  ON public.travel_time_cache
  FOR SELECT
  TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260706045043_c30970d3-8c86-4c3a-97b5-7b31372ad75b.sql
-- ---------------------------------------------------------------------------
-- Audit log for security-finding fixes / ignores.
CREATE TABLE IF NOT EXISTS public.security_finding_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  internal_id text NOT NULL,
  scanner_name text NOT NULL,
  resolution text NOT NULL CHECK (resolution IN ('fixed','ignored','reintroduced')),
  affected_endpoints text[] NOT NULL DEFAULT ARRAY[]::text[],
  affected_queries  text[] NOT NULL DEFAULT ARRAY[]::text[],
  notes text,
  resolved_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_security_finding_audit_internal ON public.security_finding_audit (internal_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_finding_audit_created ON public.security_finding_audit (created_at DESC);

GRANT SELECT ON public.security_finding_audit TO authenticated;
GRANT ALL ON public.security_finding_audit TO service_role;

ALTER TABLE public.security_finding_audit ENABLE ROW LEVEL SECURITY;

CREATE POLICY "admins read finding audit"
  ON public.security_finding_audit
  FOR SELECT
  TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

-- No INSERT policy: writes go through service role or the SECURITY DEFINER RPC below.

CREATE OR REPLACE FUNCTION public.log_security_fix(
  _internal_id text,
  _scanner_name text,
  _resolution text,
  _affected_endpoints text[],
  _affected_queries text[],
  _notes text
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE new_id uuid;
BEGIN
  IF NOT public.has_role(auth.uid(),'admin') THEN
    RAISE EXCEPTION 'forbidden';
  END IF;
  IF _resolution NOT IN ('fixed','ignored','reintroduced') THEN
    RAISE EXCEPTION 'invalid resolution: %', _resolution;
  END IF;
  INSERT INTO public.security_finding_audit
    (internal_id, scanner_name, resolution, affected_endpoints, affected_queries, notes, resolved_by)
  VALUES
    (_internal_id, _scanner_name, _resolution,
     COALESCE(_affected_endpoints, ARRAY[]::text[]),
     COALESCE(_affected_queries, ARRAY[]::text[]),
     _notes, auth.uid())
  RETURNING id INTO new_id;

  INSERT INTO public.audit_events (actor_id, action, entity, entity_id, meta)
  VALUES (auth.uid(), 'security.finding_' || _resolution, 'security_finding_audit', new_id,
          jsonb_build_object('internal_id', _internal_id, 'scanner_name', _scanner_name));
  RETURN new_id;
END $$;

REVOKE ALL ON FUNCTION public.log_security_fix(text,text,text,text[],text[],text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.log_security_fix(text,text,text,text[],text[],text) TO authenticated;

-- Backfill entries for the three findings already fixed in earlier turns.
INSERT INTO public.security_finding_audit
  (internal_id, scanner_name, resolution, affected_endpoints, affected_queries, notes)
VALUES
  ('seo_settings_unauthed', 'agent_security', 'fixed',
   ARRAY['getSeoSettings'],
   ARRAY[]::text[],
   'Added requireSupabaseAuth middleware and admin has_role check; non-admins receive {settings:null, error:"Forbidden"}.'),
  ('provider_availability_public_read', 'supabase_lov', 'fixed',
   ARRAY[]::text[],
   ARRAY['provider_availability SELECT (public role)'],
   'Replaced USING(true) policy with EXISTS(providers WHERE id=provider_id AND is_active=true).'),
  ('travel_time_cache_broad_authenticated_read', 'supabase_lov', 'fixed',
   ARRAY[]::text[],
   ARRAY['travel_time_cache SELECT (authenticated role)'],
   'Dropped broad "auth reads travel cache" policy; replaced with admin-only. Server-side writes continue via service role.');

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260708124839_0917b340-f9c5-452b-8851-fcc3fde4af34.sql
-- ---------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_ssa_source_ip_received_at
  ON public.security_sync_attempts (source_ip, received_at DESC);
CREATE INDEX IF NOT EXISTS idx_ssa_received_at
  ON public.security_sync_attempts (received_at DESC);
CREATE INDEX IF NOT EXISTS idx_ssa_status_received_at
  ON public.security_sync_attempts (status, received_at DESC);

CREATE INDEX IF NOT EXISTS idx_crl_created_at
  ON public.chw_requeue_log (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_crl_assignment_id
  ON public.chw_requeue_log (assignment_id);
CREATE INDEX IF NOT EXISTS idx_crl_actor_id_created_at
  ON public.chw_requeue_log (actor_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_crl_scope_created_at
  ON public.chw_requeue_log (scope, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_sfa_created_at
  ON public.security_finding_audit (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_sfa_internal_id
  ON public.security_finding_audit (internal_id);
CREATE INDEX IF NOT EXISTS idx_sfa_resolution
  ON public.security_finding_audit (resolution);

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260709114504_b141efc1-6844-4a85-b104-33052a5e9141.sql
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.security_sync_metrics_daily AS
SELECT
  date_trunc('day', received_at) AS day,
  status,
  count(*)::int AS count,
  sum(payload_bytes)::bigint AS bytes,
  avg(duration_ms)::int AS avg_duration_ms,
  max(received_at) AS last_seen
FROM public.security_sync_attempts
GROUP BY 1, 2;

REVOKE ALL ON public.security_sync_metrics_daily FROM PUBLIC;
GRANT SELECT ON public.security_sync_metrics_daily TO service_role;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260803095117_be1b4c39-2096-43fa-b168-354a7025a81b.sql
-- ---------------------------------------------------------------------------
ALTER VIEW public.security_sync_metrics_daily SET (security_invoker = on);

REVOKE ALL ON FUNCTION public.log_security_fix(text, text, text, text[], text[], text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.log_security_fix(text, text, text, text[], text[], text) FROM anon;
GRANT EXECUTE ON FUNCTION public.log_security_fix(text, text, text, text[], text[], text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.log_security_fix(text, text, text, text[], text[], text) TO service_role;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260803101437_a596610d-9115-4d86-86a6-1c3ee1b747f6.sql
-- ---------------------------------------------------------------------------
ALTER TABLE public.security_sync_attempts DROP CONSTRAINT IF EXISTS security_sync_attempts_status_check;
ALTER TABLE public.security_sync_attempts ADD CONSTRAINT security_sync_attempts_status_check
  CHECK (status = ANY (ARRAY['accepted','invalid_signature','invalid_payload','replay','disabled','write_failed','payload_too_large','rate_limited']));

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260809110050_e3ec8644-edc2-4e66-9f5b-535c8b1d67ba.sql
-- ---------------------------------------------------------------------------
CREATE TABLE public.security_export_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  export_kind text NOT NULL,
  format text NOT NULL DEFAULT 'csv',
  filters jsonb NOT NULL DEFAULT '{}'::jsonb,
  scan_window_from timestamptz,
  scan_window_to timestamptz,
  row_count integer NOT NULL DEFAULT 0,
  duration_ms integer,
  created_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT ON public.security_export_audit TO authenticated;
GRANT ALL ON public.security_export_audit TO service_role;

ALTER TABLE public.security_export_audit ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admins can read export audit"
ON public.security_export_audit
FOR SELECT
TO authenticated
USING (public.has_role(auth.uid(), 'admin'));

CREATE INDEX idx_security_export_audit_created_at ON public.security_export_audit (created_at DESC);
CREATE INDEX idx_security_export_audit_actor ON public.security_export_audit (actor_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260809110237_45ba6a88-6fce-4ebd-be85-98ba64b2eb17.sql
-- ---------------------------------------------------------------------------
ALTER TABLE public.security_findings REPLICA IDENTITY FULL;
DO $pub_add$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'security_findings') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.security_findings;
  END IF;
END $pub_add$;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260812084433_9acafd98-0695-4f2b-b5a7-4683c54d6e88.sql
-- ---------------------------------------------------------------------------
CREATE TABLE public.security_export_jobs (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  dataset text NOT NULL,
  format text NOT NULL DEFAULT 'csv',
  filters jsonb NOT NULL DEFAULT '{}'::jsonb,
  scan_window_from timestamptz,
  scan_window_to timestamptz,
  status text NOT NULL DEFAULT 'queued',
  progress_rows integer NOT NULL DEFAULT 0,
  total_rows integer,
  result_payload text,
  result_bytes integer,
  error text,
  correlation_id text,
  started_at timestamptz,
  finished_at timestamptz,
  duration_ms integer,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT ON public.security_export_jobs TO authenticated;
GRANT ALL ON public.security_export_jobs TO service_role;

ALTER TABLE public.security_export_jobs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admins can view export jobs"
ON public.security_export_jobs FOR SELECT TO authenticated
USING (public.has_role(auth.uid(), 'admin'));

CREATE TRIGGER trg_security_export_jobs_updated
BEFORE UPDATE ON public.security_export_jobs
FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();

CREATE INDEX idx_security_export_jobs_created ON public.security_export_jobs (created_at DESC);
CREATE INDEX idx_security_export_jobs_requester ON public.security_export_jobs (requested_by, created_at DESC);

ALTER TABLE public.security_export_audit ADD COLUMN IF NOT EXISTS correlation_id text;
ALTER TABLE public.security_sync_attempts ADD COLUMN IF NOT EXISTS correlation_id text;

CREATE INDEX IF NOT EXISTS idx_security_export_audit_actor ON public.security_export_audit (actor_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_security_export_audit_kind ON public.security_export_audit (export_kind, created_at DESC);

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260909094415_707fb0d1-00c5-48bb-952b-36179c272cec.sql
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.security_export_filter_presets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL,
  name text NOT NULL,
  dataset text,
  actor_filter text,
  status_filter text,
  search text,
  scan_window_from text,
  scan_window_to text,
  date_from text,
  date_to text,
  is_shared boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT security_export_filter_presets_owner_name_key UNIQUE (owner_id, name)
);

GRANT SELECT, INSERT, UPDATE, DELETE ON public.security_export_filter_presets TO authenticated;
GRANT ALL ON public.security_export_filter_presets TO service_role;
ALTER TABLE public.security_export_filter_presets ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admins read own or shared presets"
  ON public.security_export_filter_presets FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin') AND (owner_id = auth.uid() OR is_shared));
CREATE POLICY "Admins create own presets"
  ON public.security_export_filter_presets FOR INSERT TO authenticated
  WITH CHECK (public.has_role(auth.uid(), 'admin') AND owner_id = auth.uid());
CREATE POLICY "Admins update own presets"
  ON public.security_export_filter_presets FOR UPDATE TO authenticated
  USING (public.has_role(auth.uid(), 'admin') AND owner_id = auth.uid())
  WITH CHECK (owner_id = auth.uid());
CREATE POLICY "Admins delete own presets"
  ON public.security_export_filter_presets FOR DELETE TO authenticated
  USING (public.has_role(auth.uid(), 'admin') AND owner_id = auth.uid());

CREATE INDEX IF NOT EXISTS security_export_filter_presets_owner_idx
  ON public.security_export_filter_presets (owner_id, name);

CREATE TABLE IF NOT EXISTS public.security_retention_settings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dataset text NOT NULL UNIQUE,
  retention_days integer NOT NULL DEFAULT 180,
  payload_retention_days integer NOT NULL DEFAULT 7,
  last_run_at timestamptz,
  last_deleted_count integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT, INSERT, UPDATE ON public.security_retention_settings TO authenticated;
GRANT ALL ON public.security_retention_settings TO service_role;
ALTER TABLE public.security_retention_settings ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admins read retention settings"
  ON public.security_retention_settings FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "Admins write retention settings"
  ON public.security_retention_settings FOR INSERT TO authenticated
  WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "Admins edit retention settings"
  ON public.security_retention_settings FOR UPDATE TO authenticated
  USING (public.has_role(auth.uid(), 'admin'))
  WITH CHECK (public.has_role(auth.uid(), 'admin'));

CREATE TABLE IF NOT EXISTS public.security_retention_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  dataset text NOT NULL,
  deleted_rows integer NOT NULL DEFAULT 0,
  cleared_payloads integer NOT NULL DEFAULT 0,
  duration_ms integer,
  error text,
  created_at timestamptz NOT NULL DEFAULT now()
);

GRANT SELECT ON public.security_retention_runs TO authenticated;
GRANT ALL ON public.security_retention_runs TO service_role;
ALTER TABLE public.security_retention_runs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Admins read retention runs"
  ON public.security_retention_runs FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

CREATE INDEX IF NOT EXISTS security_retention_runs_created_idx
  ON public.security_retention_runs (created_at DESC);

ALTER TABLE public.security_export_jobs
  ADD COLUMN IF NOT EXISTS attempt_count integer NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS attempt_history jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS download_token_hash text,
  ADD COLUMN IF NOT EXISTS download_token_expires_at timestamptz,
  ADD COLUMN IF NOT EXISTS download_consumed_at timestamptz;

INSERT INTO public.security_retention_settings (dataset, retention_days, payload_retention_days)
VALUES ('security_export_audit', 180, 7), ('security_export_jobs', 90, 7)
ON CONFLICT (dataset) DO NOTHING;

CREATE TRIGGER update_security_export_filter_presets_updated_at
  BEFORE UPDATE ON public.security_export_filter_presets
  FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();

CREATE TRIGGER update_security_retention_settings_updated_at
  BEFORE UPDATE ON public.security_retention_settings
  FOR EACH ROW EXECUTE FUNCTION public.tg_set_updated_at();

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260914192253_88b36b41-2414-43b2-aa97-c4338369b7fd.sql
-- ---------------------------------------------------------------------------
ALTER TABLE public.security_export_jobs ADD COLUMN IF NOT EXISTS download_token_actor uuid;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20260916122739_8071e9a7-4d62-4d10-b91f-7facbdcc1652.sql
-- ---------------------------------------------------------------------------
ALTER TABLE public.security_export_jobs ADD COLUMN IF NOT EXISTS notify_email text;
ALTER TABLE public.security_export_jobs ADD COLUMN IF NOT EXISTS notified_at timestamptz;

-- ---------------------------------------------------------------------------
-- Source: supabase/migrations/20261219000000_harden_access_controls.sql
-- ---------------------------------------------------------------------------
-- Security hardening — 2026-12-19
-- Covers the open scanner findings:
--   * slot holds can no longer be held for decades
--   * signed-in users can no longer probe other users' roles
--   * role/bootstrap RPCs are no longer executable by clients
--   * provider / patient / CHW rows cannot be re-parented or reactivated by non-admins
--   * inactive (removed) CHWs lose access to assignments and check-ins
--   * export download links are revoked when the admin role is removed
-- All statements are idempotent so the migration can be re-applied safely.

-- ---------------------------------------------------------------------------
-- 1) Slot holds: clamp TTL, booking horizon and slot length
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.acquire_slot_hold(
  _provider_id uuid, _starts_at timestamptz, _ends_at timestamptz, _ttl_seconds int DEFAULT 180
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  new_id uuid;
  new_exp timestamptz;
  conflict_count int;
  ttl int;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'unauthenticated'; END IF;
  IF _ends_at <= _starts_at THEN RAISE EXCEPTION 'invalid range'; END IF;

  -- A hold may never last longer than 10 minutes, regardless of what the client asks for.
  ttl := GREATEST(60, LEAST(COALESCE(_ttl_seconds, 180), 600));

  -- Holds are only for near-term slots of normal length.
  IF _starts_at < now() - interval '1 minute' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'starts_in_past');
  END IF;
  IF _starts_at > now() + interval '90 days' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'starts_too_far');
  END IF;
  IF _ends_at > _starts_at + interval '4 hours' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'duration_too_long');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.providers p WHERE p.id = _provider_id AND p.is_active = true) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'provider_unavailable');
  END IF;

  PERFORM public.cleanup_expired_holds();
  PERFORM pg_advisory_xact_lock(hashtext(_provider_id::text));

  SELECT count(*) INTO conflict_count FROM public.appointments a
    WHERE a.provider_id = _provider_id
      AND a.status IN ('scheduled','in_progress')
      AND tstzrange(a.starts_at, a.ends_at, '[)') && tstzrange(_starts_at, _ends_at, '[)');
  IF conflict_count > 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'appointment_conflict');
  END IF;

  SELECT count(*) INTO conflict_count FROM public.slot_holds h
    WHERE h.provider_id = _provider_id
      AND h.expires_at > now()
      AND h.patient_id <> auth.uid()
      AND tstzrange(h.starts_at, h.ends_at, '[)') && tstzrange(_starts_at, _ends_at, '[)');
  IF conflict_count > 0 THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'hold_conflict');
  END IF;

  -- Replace any existing hold by same patient on same provider range
  DELETE FROM public.slot_holds WHERE patient_id = auth.uid() AND provider_id = _provider_id;

  new_exp := now() + make_interval(secs => ttl);
  INSERT INTO public.slot_holds (provider_id, patient_id, starts_at, ends_at, expires_at)
  VALUES (_provider_id, auth.uid(), _starts_at, _ends_at, new_exp)
  RETURNING id INTO new_id;

  INSERT INTO public.audit_events (actor_id, action, entity, entity_id, meta)
  VALUES (auth.uid(), 'hold.acquired', 'slot_holds', new_id,
          jsonb_build_object('provider_id', _provider_id, 'starts_at', _starts_at, 'ends_at', _ends_at, 'ttl_seconds', ttl));

  RETURN jsonb_build_object('ok', true, 'hold_id', new_id, 'expires_at', new_exp);
END $$;

REVOKE ALL ON FUNCTION public.acquire_slot_hold(uuid, timestamptz, timestamptz, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.acquire_slot_hold(uuid, timestamptz, timestamptz, integer) TO authenticated;

-- ---------------------------------------------------------------------------
-- 2) has_role: a non-admin can only check their own roles
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.has_role(_user_id uuid, _role public.app_role)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE
    WHEN auth.role() = 'service_role' THEN
      EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role)
    WHEN auth.uid() IS NULL THEN false
    WHEN _user_id = auth.uid() THEN
      EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role)
    WHEN EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = auth.uid() AND role = 'admin') THEN
      EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role)
    ELSE false
  END
$$;

REVOKE ALL ON FUNCTION public.has_role(uuid, public.app_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_role(uuid, public.app_role) TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 3) Privileged role RPCs: server-side (service_role) only
-- ---------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.bootstrap_first_admin(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.grant_role(uuid, public.app_role) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.revoke_role(uuid, public.app_role) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.decide_role_request(uuid, boolean) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cleanup_expired_holds() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.bootstrap_first_admin(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.grant_role(uuid, public.app_role) TO service_role;
GRANT EXECUTE ON FUNCTION public.revoke_role(uuid, public.app_role) TO service_role;
GRANT EXECUTE ON FUNCTION public.decide_role_request(uuid, boolean) TO service_role;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_holds() TO service_role;

-- ---------------------------------------------------------------------------
-- 4) Providers: stops self-reparenting / rating / activation changes
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "providers update self" ON public.providers;
CREATE POLICY "providers update self" ON public.providers
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid() AND is_active = true)
  WITH CHECK (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.guard_provider_admin_columns()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL
     AND NOT public.has_role(auth.uid(), 'admin')
     AND (NEW.user_id IS DISTINCT FROM OLD.user_id
          OR NEW.rating IS DISTINCT FROM OLD.rating
          OR NEW.is_active IS DISTINCT FROM OLD.is_active) THEN
    RAISE EXCEPTION 'provider account, rating and activation are administrator-managed'
      USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS providers_guard_admin_columns ON public.providers;
CREATE TRIGGER providers_guard_admin_columns
BEFORE UPDATE ON public.providers
FOR EACH ROW EXECUTE FUNCTION public.guard_provider_admin_columns();

-- ---------------------------------------------------------------------------
-- 5) Appointments: UPDATE policies must also check the NEW row
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "patient updates own appts" ON public.appointments;
CREATE POLICY "patient updates own appts" ON public.appointments
  FOR UPDATE TO authenticated
  USING (patient_id = auth.uid())
  WITH CHECK (patient_id = auth.uid());

DROP POLICY IF EXISTS "provider updates assigned appts" ON public.appointments;
CREATE POLICY "provider updates assigned appts" ON public.appointments
  FOR UPDATE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.providers p WHERE p.id = provider_id AND p.user_id = auth.uid()))
  WITH CHECK (EXISTS (SELECT 1 FROM public.providers p WHERE p.id = provider_id AND p.user_id = auth.uid()));

-- ---------------------------------------------------------------------------
-- 6) CHW workers: cannot self-reactivate or change owner
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "chw updates own row" ON public.chw_workers;
CREATE POLICY "chw updates own row" ON public.chw_workers
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid() AND is_active = true)
  WITH CHECK (user_id = auth.uid() AND is_active = true);

CREATE OR REPLACE FUNCTION public.guard_chw_worker_admin_columns()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NOT NULL
     AND NOT public.has_role(auth.uid(), 'admin')
     AND (NEW.user_id IS DISTINCT FROM OLD.user_id
          OR NEW.is_active IS DISTINCT FROM OLD.is_active) THEN
    RAISE EXCEPTION 'CHW activation and ownership are administrator-managed'
      USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS chw_workers_guard_admin_columns ON public.chw_workers;
CREATE TRIGGER chw_workers_guard_admin_columns
BEFORE UPDATE ON public.chw_workers
FOR EACH ROW EXECUTE FUNCTION public.guard_chw_worker_admin_columns();

-- ---------------------------------------------------------------------------
-- 7) Inactive (removed) CHWs lose access to assignments and check-ins
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "chw sees own assignments" ON public.chw_assignments;
CREATE POLICY "chw sees own assignments" ON public.chw_assignments
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.chw_workers w
    WHERE w.id = chw_assignments.chw_id AND w.user_id = auth.uid() AND w.is_active = true
  ));

DROP POLICY IF EXISTS "chw updates own assignments" ON public.chw_assignments;
CREATE POLICY "chw updates own assignments" ON public.chw_assignments
  FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.chw_workers w
    WHERE w.id = chw_assignments.chw_id AND w.user_id = auth.uid() AND w.is_active = true
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.chw_workers w
    WHERE w.id = chw_assignments.chw_id AND w.user_id = auth.uid() AND w.is_active = true
  ));

DROP POLICY IF EXISTS "chw inserts own checkins" ON public.chw_check_ins;
CREATE POLICY "chw inserts own checkins" ON public.chw_check_ins
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.chw_workers w
    WHERE w.id = chw_check_ins.chw_id AND w.user_id = auth.uid() AND w.is_active = true
  ));

DROP POLICY IF EXISTS "chw sees own checkins" ON public.chw_check_ins;
CREATE POLICY "chw sees own checkins" ON public.chw_check_ins
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.chw_workers w
    WHERE w.id = chw_check_ins.chw_id AND w.user_id = auth.uid() AND w.is_active = true
  ));

DROP POLICY IF EXISTS "providers read chw for their patients" ON public.chw_workers;
CREATE POLICY "providers read chw for their patients" ON public.chw_workers
  FOR SELECT TO authenticated
  USING (
    has_role(auth.uid(), 'provider'::app_role)
    AND is_active = true
    AND EXISTS (
      SELECT 1
      FROM public.chw_assignments ca
      JOIN public.appointments a ON a.patient_id = ca.patient_id
      JOIN public.providers p ON p.id = a.provider_id
      WHERE ca.chw_id = chw_workers.id AND p.user_id = auth.uid()
    )
  );

-- ---------------------------------------------------------------------------
-- 8) Export downloads: revoke outstanding links when admin role is removed
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.revoke_export_tokens_on_admin_loss()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF OLD.role = 'admin' THEN
    UPDATE public.security_export_jobs
       SET download_token_hash = NULL,
           download_token_expires_at = NULL,
           download_token_actor = NULL
     WHERE download_token_actor = OLD.user_id
        OR requested_by = OLD.user_id;
  END IF;
  RETURN OLD;
END $$;

DROP TRIGGER IF EXISTS user_roles_revoke_export_tokens ON public.user_roles;
CREATE TRIGGER user_roles_revoke_export_tokens
AFTER DELETE ON public.user_roles
FOR EACH ROW EXECUTE FUNCTION public.revoke_export_tokens_on_admin_loss();

-- Clear any links already issued to users who are no longer admins.
UPDATE public.security_export_jobs j
   SET download_token_hash = NULL,
       download_token_expires_at = NULL,
       download_token_actor = NULL
 WHERE j.download_token_actor IS NOT NULL
   AND NOT EXISTS (
     SELECT 1 FROM public.user_roles r
     WHERE r.user_id = j.download_token_actor AND r.role = 'admin'
   );

-- ---------------------------------------------------------------------------
-- Source: drizzle/migrations/0000_guard_first_admin_and_provider_rating.sql
-- ---------------------------------------------------------------------------
REVOKE EXECUTE ON FUNCTION public.bootstrap_first_admin(uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.prevent_provider_rating_self_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF NEW.rating IS DISTINCT FROM OLD.rating
     AND auth.uid() IS NOT NULL
     AND NOT public.has_role(auth.uid(), 'admin') THEN
    RAISE EXCEPTION 'rating can only be changed by administrators'
      USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS providers_guard_rating ON public.providers;
CREATE TRIGGER providers_guard_rating
BEFORE UPDATE ON public.providers
FOR EACH ROW EXECUTE FUNCTION public.prevent_provider_rating_self_change();

-- ---------------------------------------------------------------------------
-- Source: drizzle/migrations/0001_add_admin_alert_settings.sql
-- ---------------------------------------------------------------------------
CREATE TABLE public.admin_alert_settings (
  id integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  alert_email text NOT NULL DEFAULT 'alvo4breezy@gmail.com',
  spike_window_minutes integer NOT NULL DEFAULT 15 CHECK (spike_window_minutes BETWEEN 1 AND 1440),
  spike_threshold integer NOT NULL DEFAULT 5 CHECK (spike_threshold BETWEEN 1 AND 1000),
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.admin_alert_settings (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.admin_alert_settings ENABLE ROW LEVEL SECURITY;

CREATE POLICY "admins read alert settings"
  ON public.admin_alert_settings FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

CREATE POLICY "admins update alert settings"
  ON public.admin_alert_settings FOR UPDATE TO authenticated
  USING (public.has_role(auth.uid(), 'admin'))
  WITH CHECK (public.has_role(auth.uid(), 'admin'));

GRANT SELECT, UPDATE ON public.admin_alert_settings TO authenticated;
GRANT ALL ON public.admin_alert_settings TO service_role;

-- ---------------------------------------------------------------------------
-- Backfill auth users that were created before this schema existed.
-- New sign-ups are handled automatically by the on_auth_user_created trigger.
-- ---------------------------------------------------------------------------
INSERT INTO public.profiles (id, full_name, email)
SELECT u.id,
       COALESCE(u.raw_user_meta_data->>'full_name', split_part(u.email, '@', 1)),
       u.email
FROM auth.users u
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.user_roles (user_id, role)
SELECT u.id, 'patient'::public.app_role
FROM auth.users u
ON CONFLICT (user_id, role) DO NOTHING;
