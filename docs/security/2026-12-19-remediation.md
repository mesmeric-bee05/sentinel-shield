# Security remediation — 2026-12-19

This round closes the access-permission and app-action findings from the
latest scan. The fixes are in commit `510b074` (code + migration) and are
pinned by `tests/security/dec19-fixes.test.ts`.

## Finding → fix mapping

| Finding | Fix | Where |
| --- | --- | --- |
| Any signed-in user can block appointment times / reserve slots for decades | Hold lifetime clamped to 60–600 seconds, slot must start within 90 days, slot length capped at 4 hours, provider must be active. The server function also rejects out-of-range starts. | `acquire_slot_hold` (migration `20261219000000`), `src/lib/holds.functions.ts` |
| Some actions can reach other users' records | `has_role` now only answers for the caller unless the caller is an admin; admin-only RPCs are revoked from `authenticated`. | migration `20261219000000` |
| Users can award themselves a role / money / a win | `bootstrap_first_admin`, `grant_role`, `revoke_role`, `decide_role_request` are `service_role` only. Provider and appointment UPDATE policies now have `WITH CHECK`. Provider `user_id`, `rating`, `is_active` are guarded by trigger. | migration `20261219000000` |
| Removed collaborators keep their access | CHW `chw_workers` update requires an active row; trigger blocks non-admin changes to `is_active` / `user_id`; assignment and check-in RLS require `w.is_active = true`. | migration `20261219000000`, `src/lib/chw.functions.ts` |
| Any CHW can reactivate their own account | Same trigger and policy as above. | migration `20261219000000` |
| Any provider can route patient data to any worker | `dispatchAssignment` validates that `preferred_chw_id` is an active worker. | `src/lib/chw.functions.ts` |
| Anyone with the link can download exports after admin revocation | Download route re-checks `user_roles` for the actor before serving. A trigger clears outstanding export tokens when an admin role is deleted; existing tokens are cleared by the migration. | `src/routes/api/public/security-export-download.ts`, migration `20261219000000` |
| Others can send messages or use service credits through your app | SEO/GSC actions and audits use one fail-closed admin check against `user_roles` (service-role read); no longer rely on the client RPC. | `src/lib/seo.functions.ts` |

## Database bootstrap

The production Supabase project had an empty `public` schema. A single
bootstrap script now builds the complete backend:

- `supabase/bootstrap/000_full_schema.sql` — all migrations (Supabase +
  Drizzle) in order, with guarded `pg_cron` and realtime publication
  statements. Verified against a real PostgreSQL engine: 28 tables,
  17 functions, 65 policies, 13 triggers, and the sign-up trigger creates a
  profile + patient role.
- Run it once in the Supabase SQL Editor. It never drops data.

## CI

`.github/workflows/ci.yml` now runs `test:dec19-fixes` after the Nov 1 suite.
The `CI` and `Security scan gate` workflows pass on `main`.
