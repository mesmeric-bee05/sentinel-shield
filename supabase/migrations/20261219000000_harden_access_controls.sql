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
