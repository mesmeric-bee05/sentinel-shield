export function shouldSendSyncSpikeAlert(failureCount: number, threshold: number): boolean {
  return Number.isFinite(failureCount) && Number.isFinite(threshold) && failureCount >= threshold;
}

export function syncSpikeAlertIdempotencyKey(nowMs: number, windowMinutes: number): string {
  const windowMs = Math.max(1, Math.trunc(windowMinutes)) * 60_000;
  const bucket = Math.floor(nowMs / windowMs);
  return `sync-spike-${bucket}-${Math.max(1, Math.trunc(windowMinutes))}`;
}