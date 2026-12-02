import { z } from "zod";

export const AdminAlertSettingsInput = z.object({
  alert_email: z.string().trim().email().max(254),
  spike_window_minutes: z.number().int().min(1).max(1440),
  spike_threshold: z.number().int().min(1).max(1000),
});

export type AdminAlertSettings = z.infer<typeof AdminAlertSettingsInput>;

export function shouldTriggerSyncSpike(failureCount: number, threshold: number): boolean {
  return failureCount >= threshold;
}

export function syncSpikeBucket(nowMs: number, windowMinutes: number): number {
  return Math.floor(nowMs / (windowMinutes * 60_000));
}

export function syncSpikeIdempotencyKey(nowMs: number, windowMinutes: number): string {
  return `sync-spike-${syncSpikeBucket(nowMs, windowMinutes)}-${windowMinutes}`;
}

export function bookingAlertIdempotencyKey(appointmentId: string): string {
  return `admin-booking-alert-${appointmentId}`;
}

export function exportOutcomeIdempotencyKey(jobId: string, status: "complete" | "failed"): string {
  return `export-job-${jobId}-${status}`;
}

export function countSyncFailuresByStatus(rows: ReadonlyArray<{ status?: string | null }>): Record<string, number> {
  const counts: Record<string, number> = {};
  for (const row of rows) {
    const status = row.status || "unknown";
    counts[status] = (counts[status] ?? 0) + 1;
  }
  return counts;
}

export async function runBestEffort<T>(operation: () => Promise<T>): Promise<void> {
  try {
    await operation();
  } catch {
    // Notification delivery is never allowed to break the triggering workflow.
  }
}