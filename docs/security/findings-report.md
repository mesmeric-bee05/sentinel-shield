# Security findings report

_Updated 2026-12-19 from the latest scan and commit `510b074`._

| Bucket | Count |
|---|---|
| Resolved (fixed) | 9 |
| Intentionally documented (ignored) | 2 |
| Remaining (open) | 0 |
| Total tracked | 11 |

## Remaining (open)

_None._

## Resolved (fixed)

| Internal ID | Severity | Scanner | Resource | Title |
|---|---|---|---|---|
| `slot_hold_unbounded_ttl` | warn | supabase_lov | public.acquire_slot_hold | Any signed-in user can block appointment times / reserve slots for decades |
| `definer_reach_other_users` | warn | supabase_lov | public.has_role, public.bootstrap_first_admin | Some actions can reach other users' records |
| `self_award_role` | warn | supabase_lov | public.grant_role, public.revoke_role, public.decide_role_request | Users can award themselves a role, money, or a win |
| `removed_chw_keeps_access` | warn | supabase_lov | public.chw_workers, public.chw_assignments, public.chw_check_ins | Removed collaborators keep their access |
| `chw_self_reactivate` | warn | supabase_lov | public.chw_workers | Any community health worker can reactivate their own account |
| `provider_routes_any_worker` | warn | app_action | dispatchAssignment (src/lib/chw.functions.ts) | Any provider can route patient data to any worker |
| `export_link_after_revocation` | warn | app_action | /api/public/security-export-download | Anyone with the link can download exports after admin revocation |
| `seo_action_admin_gate` | warn | app_action | requestGscToken, verifyAndSubmitSite, resubmitSitemap (src/lib/seo.functions.ts) | Others can send messages or use service credits through your app |
| `provider_self_reparent` | warn | supabase_lov | public.providers, public.appointments | Provider / patient UPDATE policies missing WITH CHECK |

See `docs/security/2026-12-19-remediation.md` for the exact fix and test for each row.

## Intentionally documented

| Internal ID | Severity | Scanner | Resource | Title | Last seen |
|---|---|---|---|---|---|
| `care_facilities_phone_public` | warn | supabase_lov | public.care_facilities | Care facility phone numbers publicly exposed | 2026-07-03T17:32:41Z |
| `SUPA_authenticated_security_definer_function_executable` | warn | supabase | public.has_role, acquire_slot_hold, release_slot_hold, log_audit, admin_count, cleanup_expired_holds, handle_new_user | Signed-in users can execute SECURITY DEFINER functions | 2026-07-03T17:32:41Z |

## Remediation audit trail

| Recorded | Internal ID | Resolution | Endpoints | Notes |
|---|---|---|---|---|
| 2026-12-19 | `slot_hold_unbounded_ttl` | fixed | holdSlot, acquire_slot_hold | TTL clamped to 60–600s, start within 90 days, slot ≤ 4h, active provider required. |
| 2026-12-19 | `definer_reach_other_users` | fixed | has_role, bootstrap_first_admin | has_role answers only for the caller unless admin; bootstrap/role RPCs revoked from clients. |
| 2026-12-19 | `self_award_role` | fixed | providers, appointments policies | UPDATE policies gained WITH CHECK; provider user_id/rating/is_active guarded by trigger. |
| 2026-12-19 | `removed_chw_keeps_access` | fixed | chw_workers, chw_assignments, chw_check_ins | Active-worker requirement in RLS and server functions; trigger blocks self-reactivation. |
| 2026-12-19 | `chw_self_reactivate` | fixed | chw_workers | Non-admin is_active/user_id changes rejected by trigger. |
| 2026-12-19 | `provider_routes_any_worker` | fixed | dispatchAssignment | preferred_chw_id must be an existing active worker. |
| 2026-12-19 | `export_link_after_revocation` | fixed | /api/public/security-export-download | Route re-checks admin role; DB trigger clears tokens on role loss. |
| 2026-12-19 | `seo_action_admin_gate` | fixed | seo.functions.ts | Fail-closed server-side admin lookup for all GSC/SEO actions. |
| 2026-12-19 | `provider_self_reparent` | fixed | providers, appointments | WITH CHECK added to self/assigned UPDATE policies. |
| 2026-08-03 | `room_event_no_authz` | fixed | logRoomEvent, /app/room/$appointmentId | Participation check before writing room audit events. |
| 2026-07-06 | `seo_settings_unauthed` | fixed | getSeoSettings | Auth + admin check added. |
| 2026-07-06 | `provider_availability_public_read` | fixed | provider_availability | Public read restricted to active providers. |
| 2026-07-06 | `travel_time_cache_broad_authenticated_read` | fixed | travel_time_cache | Broad authenticated read replaced with admin-only. |
