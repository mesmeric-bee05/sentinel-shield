// Regression checks for the findings fixed on 2026-12-19.
// Pure-code assertions: no network or database needed.
import { readFileSync, readdirSync } from "node:fs";

let pass = 0, fail = 0;
function check(name: string, ok: boolean) {
  if (ok) { pass++; console.log(`✓ ${name}`); } else { fail++; console.error(`✗ ${name}`); }
}

const migrationDirs = ["supabase/migrations", "drizzle/migrations"];
const sqlFiles = migrationDirs.flatMap((d) => {
  try { return readdirSync(d).filter((f) => f.endsWith(".sql")).map((f) => `${d}/${f}`); } catch { return []; }
});
const hardening = sqlFiles
  .map((p) => ({ p, sql: readFileSync(p, "utf8") }))
  .find((m) => m.sql.includes("guard_chw_worker_admin_columns"));
check("access-hardening migration exists", hardening !== undefined);
const sql = hardening?.sql ?? "";

// 1. Slot holds cannot be kept for decades.
check("hold TTL is clamped to 60..600 seconds", /GREATEST\(60, LEAST\(COALESCE\(_ttl_seconds, 180\), 600\)\)/.test(sql));
check("hold start cannot be in the past", sql.includes("interval '1 minute'"));
check("hold start cannot be more than 90 days ahead", sql.includes("interval '90 days'"));
check("hold length is capped", sql.includes("interval '4 hours'"));
check("hold requires an active provider", sql.includes("p.id = _provider_id AND p.is_active = true"));
const holds = readFileSync("src/lib/holds.functions.ts", "utf8");
check("hold server fn rejects far-future start", holds.includes("90 * 24 * 3600 * 1000"));

// 2. has_role cannot be used to probe other users' roles.
check("has_role limits non-admins to their own roles", sql.includes("WHEN _user_id = auth.uid() THEN"));

// 3. Privileged RPCs are not callable by signed-in clients.
check("bootstrap RPC revoked from authenticated", /REVOKE ALL ON FUNCTION public\.bootstrap_first_admin\(uuid\) FROM PUBLIC, anon, authenticated/.test(sql));
check("role grant/revoke RPCs revoked from authenticated", /REVOKE ALL ON FUNCTION public\.grant_role\(uuid, public\.app_role\) FROM PUBLIC, anon, authenticated/.test(sql));

// 4. Providers and patients cannot re-parent or self-activate rows.
check("provider self-update policy has a WITH CHECK", /CREATE POLICY "providers update self"[\s\S]*?WITH CHECK \(user_id = auth\.uid\(\)\)/.test(sql));
check("provider trigger guards user_id, rating and is_active", sql.includes("guard_provider_admin_columns") && sql.includes("NEW.is_active IS DISTINCT FROM OLD.is_active"));
check("patient appointment update has WITH CHECK", /CREATE POLICY "patient updates own appts"[\s\S]*?WITH CHECK \(patient_id = auth\.uid\(\)\)/.test(sql));
check("provider appointment update has WITH CHECK", /CREATE POLICY "provider updates assigned appts"[\s\S]*?WITH CHECK/.test(sql));

// 5. Removed CHWs cannot reactivate themselves or keep access.
check("CHW self-update requires active row", /CREATE POLICY "chw updates own row"[\s\S]*?USING \(user_id = auth\.uid\(\) AND is_active = true\)/.test(sql));
check("CHW trigger guards is_active and user_id", sql.includes("guard_chw_worker_admin_columns"));
check("CHW assignment read requires active worker", /CREATE POLICY "chw sees own assignments"[\s\S]*?w\.is_active = true/.test(sql));
check("CHW assignment update requires active worker", /CREATE POLICY "chw updates own assignments"[\s\S]*?w\.is_active = true/.test(sql));
check("CHW check-in policies require active worker", (sql.match(/w\.is_active = true/g) ?? []).length >= 4);

// 6. Export links die when admin role is revoked; route re-checks role.
check("role loss clears export download tokens", sql.includes("revoke_export_tokens_on_admin_loss") && sql.includes("download_token_hash = NULL"));
const downloadRoute = readFileSync("src/routes/api/public/security-export-download.ts", "utf8");
check("download route re-checks admin role", downloadRoute.includes("actor_not_admin") && downloadRoute.includes('.eq("role", "admin")'));
const mintFn = readFileSync("src/lib/security.functions.ts", "utf8");
check("mint function still requires admin", mintFn.includes("mintSecurityExportDownload") && mintFn.includes("assertAdmin"));

// 7. CHW provider routing validates the target worker.
const chw = readFileSync("src/lib/chw.functions.ts", "utf8");
check("dispatch validates preferred worker is active", chw.includes('error: "invalid_worker"'));
check("assignment list ignores inactive workers", chw.includes("const isChw = !!meWorker && meWorker.is_active === true;"));
check("status update ignores inactive workers", chw.includes("me.is_active !== true"));

// 8. SEO action functions use the server-side admin lookup, not the client RPC.
const seo = readFileSync("src/lib/seo.functions.ts", "utf8");
check("SEO module defines fail-closed admin lookup", seo.includes("async function isAdminUser") && seo.includes("return !error && !!data;"));
check("SEO module no longer checks admin via client RPC", !seo.includes('rpc("has_role"'));
check("every outbound GSC function keeps the admin gate", (seo.match(/const isAdmin = await isAdminUser\(context\.userId\);/g) ?? []).length >= 8);

console.log(`\n${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
