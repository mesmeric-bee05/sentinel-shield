# Deploying and connecting the live app

## Why login failed

The published app was built with environment values for the retired Supabase
project `huyukwakzepeiffslijm.supabase.co`. That host no longer exists, so:

- Email sign-in showed **Failed to fetch**.
- Google sign-in redirected to `huyukwakzepeiffslijm.supabase.co` and failed
  with `ERR_NAME_NOT_RESOLVED`.

The live project is **nrlcofkowhzukrmlbuxi**. Code now forces the public
Supabase config to the live project (`src/integrations/supabase/project.ts`),
but Lovable must rebuild and publish for the change to reach the public site.

## Lovable setup (required once)

1. Open the project in Lovable and connect it to GitHub
   `mesmeric-bee05/sentinel-shield` (branch `main`), then pull/sync the latest
   code. If Lovable cannot pull, paste this request into the Lovable editor:

   > The app points at the retired Supabase project huyukwakzepeiffslijm.
   > Update the Supabase URL to https://nrlcofkowhzukrmlbuxi.supabase.co and
   > the publishable key to sb_publishable_54DM_89_YpEN6Q1MA0-jAQ_kWM-wflq in
   > all env files and Supabase clients, then publish. Also pull the GitHub
   > repo changes from branch main.

2. In Lovable → environment variables / Supabase connection, replace every
   old value with the live project values:

   | Variable | Value |
   | --- | --- |
   | `SUPABASE_URL` | `https://nrlcofkowhzukrmlbuxi.supabase.co` |
   | `SUPABASE_PUBLISHABLE_KEY` | `sb_publishable_54DM_89_YpEN6Q1MA0-jAQ_kWM-wflq` |
   | `VITE_SUPABASE_URL` | `https://nrlcofkowhzukrmlbuxi.supabase.co` |
   | `VITE_SUPABASE_PUBLISHABLE_KEY` | `sb_publishable_54DM_89_YpEN6Q1MA0-jAQ_kWM-wflq` |
   | `VITE_SUPABASE_PROJECT_ID` | `nrlcofkowhzukrmlbuxi` |
   | `SUPABASE_SERVICE_ROLE_KEY` | secret key from Supabase → Project Settings → API keys (never commit or share it) |

   Without the new `SUPABASE_SERVICE_ROLE_KEY`, server functions (booking,
   admin pages, exports) cannot write to the live project.

3. Click **Publish** in Lovable. Then open
   https://harmony-forge-nexus.lovable.app/login and sign in with email.

## Google sign-in

Google sign-in only works after the Google provider is configured on the
**live** Supabase project:

1. Supabase → Authentication → Providers → Google: enable it and enter the
   Google OAuth client ID and secret.
2. Add this authorised redirect URL to the Google Cloud OAuth client:
   `https://nrlcofkowhzukrmlbuxi.supabase.co/auth/v1/callback`
3. Supabase → Authentication → URL Configuration:
   - Site URL: `https://harmony-forge-nexus.lovable.app`
   - Redirect URLs: `https://harmony-forge-nexus.lovable.app/**`

Email + password sign-in works without Google.

## Secret rotation checklist

The database password, GitHub token and app password were shared in chat and
must be treated as compromised:

- GitHub → Settings → Developer settings → Personal access tokens: revoke the
  token that was shared and create a new one.
- Supabase → Project Settings → Database: reset the database password.
- Supabase → Authentication → Users: change the password for
  `alvo4breezy@gmail.com`.
- Never commit `.env` (now git-ignored). Use `.env.example` as the template.
- Never share the `service_role` / secret key. The publishable key is public
  and safe in browser code.
