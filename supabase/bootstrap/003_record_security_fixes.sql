-- Record the 2026-12-19 remediation in the security tracker so the admin
-- Security tracker page shows these findings as fixed. Safe to re-run.
INSERT INTO public.security_findings (scanner_name, internal_id, title, severity, resource, status, rationale, first_seen_at, last_seen_at)
VALUES
  ('app_rescan','slot_hold_unbounded_ttl','Any signed-in user can block appointment times','warn','public.acquire_slot_hold','fixed','TTL clamped to 60-600s, start within 90 days, slot <= 4h, active provider required.', now(), now()),
  ('app_rescan','definer_reach_other_users','Some actions can reach other users'' records','warn','public.has_role, public.bootstrap_first_admin','fixed','has_role answers only for the caller unless admin; admin-only RPCs revoked from clients.', now(), now()),
  ('app_rescan','self_award_role','Users can award themselves a role, money, or a win','warn','public.providers, public.appointments','fixed','UPDATE policies gained WITH CHECK; provider user_id/rating/is_active guarded by trigger.', now(), now()),
  ('app_rescan','removed_chw_keeps_access','Removed collaborators keep their access','warn','public.chw_workers, public.chw_assignments, public.chw_check_ins','fixed','Active-worker requirement in RLS and server functions; trigger blocks self-reactivation.', now(), now()),
  ('app_rescan','chw_self_reactivate','Any community health worker can reactivate their own account','warn','public.chw_workers','fixed','Non-admin is_active/user_id changes rejected by trigger.', now(), now()),
  ('app_rescan','provider_routes_any_worker','Any provider can route patient data to any worker','warn','dispatchAssignment (src/lib/chw.functions.ts)','fixed','preferred_chw_id must be an existing active worker.', now(), now()),
  ('app_rescan','export_link_after_revocation','Anyone with the link can download exports after admin revocation','warn','/api/public/security-export-download','fixed','Route re-checks admin role; DB trigger clears tokens on role loss.', now(), now()),
  ('app_rescan','seo_action_admin_gate','Others can send messages or use service credits through your app','warn','src/lib/seo.functions.ts','fixed','Fail-closed server-side admin lookup for all GSC/SEO actions.', now(), now()),
  ('app_rescan','provider_self_reparent','Provider and patient UPDATE policies missing WITH CHECK','warn','public.providers, public.appointments','fixed','WITH CHECK added to self/assigned UPDATE policies.', now(), now())
ON CONFLICT (scanner_name, internal_id) DO UPDATE
  SET status = EXCLUDED.status, rationale = EXCLUDED.rationale, last_seen_at = EXCLUDED.last_seen_at;

INSERT INTO public.security_finding_audit (internal_id, scanner_name, resolution, affected_endpoints, affected_queries, notes)
VALUES
  ('slot_hold_unbounded_ttl','app_rescan','fixed',ARRAY['holdSlot','acquire_slot_hold'],ARRAY[]::text[],'TTL clamped to 60-600s; start within 90 days; slot <= 4h; active provider required.'),
  ('definer_reach_other_users','app_rescan','fixed',ARRAY['has_role','bootstrap_first_admin'],ARRAY[]::text[],'has_role scoped to caller/admin; admin RPCs revoked from authenticated.'),
  ('self_award_role','app_rescan','fixed',ARRAY[]::text[],ARRAY['providers UPDATE','appointments UPDATE'],'WITH CHECK on self/assigned UPDATE policies; guard trigger on provider admin columns.'),
  ('removed_chw_keeps_access','app_rescan','fixed',ARRAY['listAssignments','updateAssignmentStatus'],ARRAY['chw_workers SELECT','chw_assignments SELECT','chw_check_ins SELECT'],'Inactive workers lose access in RLS and server functions.'),
  ('chw_self_reactivate','app_rescan','fixed',ARRAY[]::text[],ARRAY['chw_workers UPDATE'],'Trigger rejects non-admin is_active/user_id changes.'),
  ('provider_routes_any_worker','app_rescan','fixed',ARRAY['dispatchAssignment'],ARRAY[]::text[],'Preferred worker must be active.'),
  ('export_link_after_revocation','app_rescan','fixed',ARRAY['/api/public/security-export-download'],ARRAY[]::text[],'Admin role re-checked on download; tokens cleared on role loss.'),
  ('seo_action_admin_gate','app_rescan','fixed',ARRAY['requestGscToken','verifyAndSubmitSite','resubmitSitemap'],ARRAY[]::text[],'Fail-closed server-side admin lookup.'),
  ('provider_self_reparent','app_rescan','fixed',ARRAY[]::text[],ARRAY['providers UPDATE','appointments UPDATE'],'WITH CHECK added.')
ON CONFLICT DO NOTHING;
