// Canonical Supabase project for this app.
//
// The app was first generated against the project `huyukwakzepeiffslijm`,
// which no longer exists. Build environments that still carry those old
// values (Lovable Cloud settings, cached env, old .env copies) must not be
// allowed to send auth or data requests to the dead host. The publishable
// key below is designed for browser use and is protected by row-level
// security; it is not a secret.
export const LIVE_SUPABASE_URL = "https://nrlcofkowhzukrmlbuxi.supabase.co";
export const LIVE_SUPABASE_PUBLISHABLE_KEY = "sb_publishable_54DM_89_YpEN6Q1MA0-jAQ_kWM-wflq";
export const LIVE_SUPABASE_PROJECT_ID = "nrlcofkowhzukrmlbuxi";

const RETIRED_REFS = ["huyukwakzepeiffslijm"];

export function isRetiredSupabaseUrl(url: string | null | undefined): boolean {
  if (!url) return false;
  return RETIRED_REFS.some((ref) => url.includes(ref));
}

/** Return the URL that should be used, replacing missing or retired values. */
export function resolveSupabaseUrl(envUrl: string | null | undefined): string {
  if (!envUrl || isRetiredSupabaseUrl(envUrl)) return LIVE_SUPABASE_URL;
  return envUrl;
}

/**
 * Return a publishable/anon key that matches the resolved project. A key
 * minted for the retired project is useless on the live project, so in that
 * case the live publishable key is used.
 */
export function resolvePublishableKey(
  envUrl: string | null | undefined,
  envKey: string | null | undefined,
): string {
  if (!envKey || isRetiredSupabaseUrl(envUrl)) return LIVE_SUPABASE_PUBLISHABLE_KEY;
  return envKey;
}

export function resolveSupabasePublicConfig(
  envUrl: string | null | undefined,
  envKey: string | null | undefined,
): { url: string; key: string } {
  return {
    url: resolveSupabaseUrl(envUrl),
    key: resolvePublishableKey(envUrl, envKey),
  };
}
