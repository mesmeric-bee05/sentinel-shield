// Admin system report: all key totals in one place, with CSV download and print.
import { createFileRoute, redirect } from "@tanstack/react-router";
import { useEffect, useState } from "react";
import { useServerFn } from "@tanstack/react-start";
import { Download, Loader2, Printer, RefreshCw } from "lucide-react";
import { toast } from "sonner";
import { supabase } from "@/integrations/supabase/client";
import { Button } from "@/components/ui/button";
import { PageHeader } from "./app";
import { PermissionDeniedCard } from "@/components/admin/PermissionDeniedCard";
import { reasonFromResult, type ForbiddenInfo } from "@/lib/permission";
import { listAdminBookings, type AdminBooking } from "@/lib/admin-bookings.functions";
import { getSystemReport, type SystemReport } from "@/lib/system-report.functions";
import { csvEscape, timestampedName } from "@/lib/exports";

export const Route = createFileRoute("/app/admin/report")({
  beforeLoad: async () => {
    const { data } = await supabase.auth.getSession();
    if (!data.session) throw redirect({ to: "/login" });
  },
  head: () => ({ meta: [{ title: "System report — ApexCare AI" }, { name: "robots", content: "noindex" }] }),
  component: SystemReportPage,
});

const EXPORT_PAGE_SIZE = 100;
const EXPORT_MAX_ROWS = 5000;
const PREVIEW_ROWS = 100;

function SystemReportPage() {
  const reportFn = useServerFn(getSystemReport);
  const listFn = useServerFn(listAdminBookings);
  const [report, setReport] = useState<SystemReport | null>(null);
  const [bookings, setBookings] = useState<AdminBooking[]>([]);
  const [loading, setLoading] = useState(true);
  const [exporting, setExporting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [denied, setDenied] = useState<ForbiddenInfo | null>(null);

  const fmt = (s: string) => new Date(s).toLocaleString(undefined, { dateStyle: "medium", timeStyle: "short" });
  const chLabel = (c: string) => (c === "telemedicine" ? "Telemedicine" : "In person");

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      const r = await reportFn({});
      const d = reasonFromResult(r);
      if (d) { setDenied(d); setLoading(false); return; }
      if (r.error || !r.report) { setError(r.error ?? "Could not build the report."); setLoading(false); return; }
      setReport(r.report);

      const all: AdminBooking[] = [];
      for (let p = 0; p * EXPORT_PAGE_SIZE < EXPORT_MAX_ROWS; p += 1) {
        const res = await listFn({ data: { scope: "all", page: p, pageSize: EXPORT_PAGE_SIZE } });
        const d2 = reasonFromResult(res);
        if (d2) { setDenied(d2); setLoading(false); return; }
        if (res.error) break;
        all.push(...res.bookings);
        if (res.bookings.length < EXPORT_PAGE_SIZE || all.length >= res.total) break;
      }
      setBookings(all.slice(0, EXPORT_MAX_ROWS));
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not build the report.");
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => { void load(); /* eslint-disable-next-line */ }, []);

  const summaryRows = (r: SystemReport): Array<[string, string]> => [
    ["Generated at", fmt(r.generated_at)],
    ["Total appointments", String(r.appointments.total)],
    ["Upcoming appointments", String(r.appointments.upcoming)],
    ["Appointments today", String(r.appointments.today)],
    ["Completed appointments", String(r.appointments.completed)],
    ["Cancelled appointments", String(r.appointments.cancelled)],
    ["No-show appointments", String(r.appointments.no_show)],
    ["Telemedicine appointments", String(r.appointments.telemedicine)],
    ["In-person appointments", String(r.appointments.in_person)],
    ["Patients (profiles)", String(r.patients)],
    ["Providers (total)", String(r.providers.total)],
    ["Providers (active)", String(r.providers.active)],
    ["Users with patient role", String(r.roles.patient)],
    ["Users with provider role", String(r.roles.provider)],
    ["Users with admin role", String(r.roles.admin)],
    ["Security findings open", String(r.security.open)],
    ["Security findings fixed", String(r.security.fixed)],
    ["Security findings ignored", String(r.security.ignored)],
    ["CHW assignments", String(r.chw_assignments)],
    ["Audit events (last 30 days)", String(r.audit_events_last_30d)],
    ["Bookings listed in this report", String(bookings.length)],
  ];

  const exportCsv = () => {
    if (!report) return;
    setExporting(true);
    try {
      const lines: string[] = [];
      lines.push(["ApexCare AI — System report"].map(csvEscape).join(","));
      lines.push("");
      lines.push(["Metric", "Value"].map(csvEscape).join(","));
      for (const [k, v] of summaryRows(report)) lines.push([k, v].map(csvEscape).join(","));
      lines.push("");
      lines.push(["Bookings"].map(csvEscape).join(","));
      lines.push(
        ["Starts at", "Ends at", "Patient", "Patient email", "Patient phone", "Provider", "Specialty", "Channel", "Status", "Reason", "Booked at", "Appointment ID"]
          .map(csvEscape).join(","),
      );
      for (const b of bookings) {
        lines.push([
          fmt(b.starts_at), fmt(b.ends_at), b.patient_name ?? "", b.patient_email ?? "", b.patient_phone ?? "",
          b.provider_name ?? "", b.provider_specialty ?? "", chLabel(b.channel), b.status, b.reason ?? "",
          fmt(b.created_at), b.id,
        ].map(csvEscape).join(","));
      }
      const csv = "\uFEFF" + lines.join("\n") + "\n";
      const blob = new Blob([csv], { type: "text/csv;charset=utf-8" });
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = `${timestampedName("apexcare-system-report")}.csv`;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
      toast.success(`Report downloaded with ${bookings.length} booking${bookings.length === 1 ? "" : "s"}.`);
    } catch (e) {
      toast.error(e instanceof Error ? e.message : "Export failed.");
    } finally {
      setExporting(false);
    }
  };

  if (denied) return <div className="p-10"><PermissionDeniedCard info={denied} onRetry={load} /></div>;

  return (
    <div className="p-10 max-w-7xl mx-auto print-area">
      <PageHeader
        title="System report"
        sub="Live totals for the whole system, with the full booking list. Download it as CSV or print it as a PDF."
        action={
          <div className="flex items-center gap-2 no-print">
            <Button variant="ghost" size="sm" onClick={() => void load()} disabled={loading}>
              <RefreshCw className={`w-4 h-4 mr-1 ${loading ? "animate-spin" : ""}`} /> Refresh
            </Button>
            <Button variant="outline" size="sm" onClick={() => window.print()} disabled={loading || !report}>
              <Printer className="w-4 h-4 mr-1" /> Print / Save as PDF
            </Button>
            <Button size="sm" onClick={exportCsv} disabled={exporting || loading || !report}>
              {exporting ? <Loader2 className="w-4 h-4 mr-1 animate-spin" /> : <Download className="w-4 h-4 mr-1" />} Download CSV
            </Button>
          </div>
        }
      />

      {loading ? (
        <div className="rounded-2xl border border-border bg-card p-10 text-center text-sm text-muted-foreground">
          <Loader2 className="w-5 h-5 animate-spin mx-auto mb-2" /> Building the report…
        </div>
      ) : error || !report ? (
        <div className="rounded-2xl border border-border bg-card p-10 text-center text-sm text-destructive">{error ?? "Could not build the report."}</div>
      ) : (
        <div className="space-y-6">
          <p className="text-xs text-muted-foreground">Generated at {fmt(report.generated_at)}</p>

          <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-4">
            <KPI label="Total bookings" value={report.appointments.total} />
            <KPI label="Upcoming" value={report.appointments.upcoming} />
            <KPI label="Today" value={report.appointments.today} />
            <KPI label="Patients" value={report.patients} />
            <KPI label="Active providers" value={report.providers.active} />
            <KPI label="Admin users" value={report.roles.admin} />
            <KPI label="Open security findings" value={report.security.open} />
            <KPI label="CHW assignments" value={report.chw_assignments} />
          </div>

          <div className="grid lg:grid-cols-3 gap-5">
            <ReportTable
              title="Appointments by status"
              rows={[
                ["Completed", report.appointments.completed],
                ["Cancelled", report.appointments.cancelled],
                ["No-show", report.appointments.no_show],
                ["Other / scheduled / confirmed", Math.max(0, report.appointments.total - report.appointments.completed - report.appointments.cancelled - report.appointments.no_show)],
              ]}
            />
            <ReportTable
              title="Appointments by channel"
              rows={[
                ["In person", report.appointments.in_person],
                ["Telemedicine", report.appointments.telemedicine],
              ]}
            />
            <ReportTable
              title="Users and findings"
              rows={[
                ["Patient role", report.roles.patient],
                ["Provider role", report.roles.provider],
                ["Admin role", report.roles.admin],
                ["Findings open", report.security.open],
                ["Findings fixed", report.security.fixed],
                ["Findings ignored", report.security.ignored],
                ["Audit events (30 days)", report.audit_events_last_30d],
              ]}
            />
          </div>

          <div className="rounded-2xl border border-border bg-card shadow-card overflow-hidden">
            <div className="p-5 flex items-center justify-between gap-4">
              <div>
                <h3 className="font-serif text-lg">Bookings</h3>
                <p className="text-xs text-muted-foreground">
                  {bookings.length} booking{bookings.length === 1 ? "" : "s"} in total. Showing the first {Math.min(PREVIEW_ROWS, bookings.length)} on screen; the CSV has all of them.
                </p>
              </div>
            </div>
            {bookings.length === 0 ? (
              <p className="px-5 pb-5 text-sm text-muted-foreground">No bookings yet.</p>
            ) : (
              <div className="overflow-x-auto max-h-[560px] overflow-y-auto">
                <table className="w-full text-sm">
                  <thead className="bg-muted/50 text-xs uppercase tracking-wider text-muted-foreground sticky top-0">
                    <tr>
                      <th className="text-left p-3">Starts at</th>
                      <th className="text-left p-3">Patient</th>
                      <th className="text-left p-3">Provider</th>
                      <th className="text-left p-3">Channel</th>
                      <th className="text-left p-3">Status</th>
                    </tr>
                  </thead>
                  <tbody>
                    {bookings.slice(0, PREVIEW_ROWS).map((b) => (
                      <tr key={b.id} className="border-t border-border/60 align-top">
                        <td className="p-3 whitespace-nowrap">{fmt(b.starts_at)}</td>
                        <td className="p-3">
                          <div>{b.patient_name ?? "—"}</div>
                          <div className="text-xs text-muted-foreground">{b.patient_email ?? ""}</div>
                        </td>
                        <td className="p-3">
                          <div>{b.provider_name ?? "—"}</div>
                          <div className="text-xs text-muted-foreground">{b.provider_specialty ?? ""}</div>
                        </td>
                        <td className="p-3">{chLabel(b.channel)}</td>
                        <td className="p-3 capitalize">{b.status.replace("_", " ")}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}

function KPI({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-2xl border border-border bg-card p-5 shadow-card">
      <div className="font-serif text-3xl">{value}</div>
      <div className="text-xs uppercase tracking-wider text-muted-foreground mt-1">{label}</div>
    </div>
  );
}

function ReportTable({ title, rows }: { title: string; rows: Array<[string, number]> }) {
  return (
    <div className="rounded-2xl border border-border bg-card p-5 shadow-card">
      <h3 className="font-serif text-lg mb-3">{title}</h3>
      <ul className="space-y-2 text-sm">
        {rows.map(([label, value]) => (
          <li key={label} className="flex justify-between gap-4 border-b border-border/50 pb-1">
            <span className="text-muted-foreground">{label}</span>
            <span className="font-medium">{value}</span>
          </li>
        ))}
      </ul>
    </div>
  );
}
