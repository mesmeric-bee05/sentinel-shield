# Database setup (Supabase)

The app keeps its whole backend in Supabase: tables, row-level security,
database functions (RPCs), triggers and seed rows.

## Fresh project

1. Open your project at `supabase.com/dashboard`.
2. Go to **SQL Editor**, click **New query**.
3. Open `supabase/bootstrap/000_full_schema.sql` from this repo.
4. Copy the **whole SQL text** (not the file path) into the editor.
5. Click **Run**. The result should say success.
6. Open **Database → Schema Visualizer** and pick the `public` schema. You
   should see 28 tables.

The script never drops existing data. Run it once on an empty project.

What it creates:

- Tables and RLS: profiles, user_roles, providers, provider_availability,
  appointments, audit_events, role_requests, slot_holds, care_facilities,
  service_areas, travel_time_cache, chw_workers, chw_assignments,
  chw_check_ins, chw_requeue_log, email_settings, seo_settings,
  gsc_republish_log, seo_audit_runs, security_findings, security_finding_audit,
  security_sync_attempts, security_sync_metrics_daily (view),
  security_export_audit, security_export_jobs, security_export_filter_presets,
  security_retention_settings, security_retention_runs, admin_alert_settings,
  suppressed_emails.
- Triggers: auto profile + patient role on sign-up, export-token revocation
  on admin role loss, provider/CHW admin-column guards, updated_at triggers.
- RPCs: `has_role`, `acquire_slot_hold`, `release_slot_hold`,
  `cleanup_expired_holds`, `log_audit`, `log_security_fix`, `admin_count`,
  `grant_role`, `revoke_role`, `decide_role_request`, `bootstrap_first_admin`.
- Seed rows: demo care facilities, device settings, retention settings,
  accepted-risk findings and audit entries.

## Auth settings for sign-in

- **Authentication → Users**: check that your account exists.
- **Authentication → Providers → Email**: if "Confirm email" is on, new users
  cannot sign in until they click the link in the email. Turn it off for
  testing, or confirm the user from the Users page.
- **Authentication → URL Configuration**: add
  `https://harmony-forge-nexus.lovable.app` (and `http://localhost:8080` for
  local work) to Redirect URLs.

## First admin

Option A — use the app: open `/app/bootstrap`, enter the platform setup key
(server secret `ADMIN_BOOTSTRAP_SECRET`), and claim the founding admin role.

Option B — promote an existing user with SQL in the SQL Editor:

```sql
insert into public.user_roles (user_id, role)
select id, 'admin' from auth.users where email = 'your-email@example.com'
on conflict (user_id, role) do nothing;
```

## Local development

```bash
bun install --frozen-lockfile
bun run dev
```

Set `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY` and
`VITE_SUPABASE_PROJECT_ID` in `.env` (see the existing `.env` in the repo).
