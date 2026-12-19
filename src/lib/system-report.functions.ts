// Admin-only system report: totals and breakdowns for the whole app.
import { createServerFn } from "@tanstack/react-start";
import { requireSupabaseAuth } from "@/integrations/supabase/auth-middleware";

export type SystemReport = {
  generated_at: string;
  appointments: {
    total: number;
    upcoming: number;
    today: number;
    completed: number;
    cancelled: number;
    no_show: number;
    telemedicine: number;
    in_person: number;
  };
  providers: { total: number; active: number };
  patients: number;
  roles: { patient: number; provider: number; admin: number };
  security: { open: number; fixed: number; ignored: number };
  chw_assignments: number;
  audit_events_last_30d: number;
};

export const getSystemReport = createServerFn({ method: "POST" })
  .middleware([requireSupabaseAuth])
  .handler(async ({ context }) => {
    const { data: isAdmin } = await context.supabase.rpc("has_role", { _user_id: context.userId, _role: "admin" });
    if (!isAdmin) return { report: null as SystemReport | null, error: "forbidden", status: 403 };

    try {
      const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
      const q = (table: string) => supabaseAdmin.from(table as never).select("id", { count: "exact", head: true });
      const now = new Date();
      const startOfDay = new Date(now);
      startOfDay.setHours(0, 0, 0, 0);
      const endOfDay = new Date(now);
      endOfDay.setHours(23, 59, 59, 999);
      const since30 = new Date(now.getTime() - 30 * 86400000).toISOString();

      const results = await Promise.all([
        q("appointments"),
        q("appointments").gte("starts_at", now.toISOString()),
        q("appointments").gte("starts_at", startOfDay.toISOString()).lte("starts_at", endOfDay.toISOString()),
        q("appointments").eq("status", "completed"),
        q("appointments").eq("status", "cancelled"),
        q("appointments").eq("status", "no_show"),
        q("appointments").eq("channel", "telemedicine"),
        q("appointments").eq("channel", "in_person"),
        q("providers"),
        q("providers").eq("is_active", true),
        q("profiles"),
        q("user_roles").eq("role", "patient"),
        q("user_roles").eq("role", "provider"),
        q("user_roles").eq("role", "admin"),
        q("security_findings").eq("status", "open"),
        q("security_findings").eq("status", "fixed"),
        q("security_findings").eq("status", "ignored"),
        q("chw_assignments"),
        q("audit_events").gte("created_at", since30),
      ]);

      const failed = results.find((r) => r && r.error);
      if (failed) return { report: null, error: "Could not build the report." };

      const n = (i: number) => results[i]?.count ?? 0;

      const report: SystemReport = {
        generated_at: now.toISOString(),
        appointments: {
          total: n(0),
          upcoming: n(1),
          today: n(2),
          completed: n(3),
          cancelled: n(4),
          no_show: n(5),
          telemedicine: n(6),
          in_person: n(7),
        },
        providers: { total: n(8), active: n(9) },
        patients: n(10),
        roles: { patient: n(11), provider: n(12), admin: n(13) },
        security: { open: n(14), fixed: n(15), ignored: n(16) },
        chw_assignments: n(17),
        audit_events_last_30d: n(18),
      };
      return { report, error: null };
    } catch {
      return { report: null, error: "Could not build the report." };
    }
  });
