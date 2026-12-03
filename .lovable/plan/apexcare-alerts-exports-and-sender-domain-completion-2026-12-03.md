# ApexCare alerts, exports, and sender-domain completion

## Build and verify
1. Verify the current preview typecheck first. The earlier fixes are visible in `admin-alerts.server.ts` and the security-spike email template, but no current build result confirms they compile; repair any remaining errors and confirm the preview is healthy.
2. Add `/app/admin/alerts` and an admin navigation link. Reuse the existing `admin_alert_settings` record and existing activity sources. Show recent bookings and security-sync failures/spikes; let admins update the alert recipient, spike window, and threshold. Include refresh, loading, empty, error, and insufficient-permission states, and make the page work on a directly typed URL.
3. Keep the page clinically clear and accessible: use the existing design tokens and controls, clear status hierarchy, keyboard support, and reduced-motion behavior rather than a broad visual redesign.
4. Verify the real security-findings export as an authorized admin: queue a CSV job, observe its status/progress, create and redeem the expiring single-use download link, and inspect the downloaded text and `text/csv` response. Do not invent hostile production rows; use the existing hostile JSON-to-CSV regression and extend it only if a gap remains. Ensure async export search uses the project’s `ilikeTerm()` rule.
5. Run the focused alert/export/CSV/security regression checks, typecheck/build, and an admin preview walkthrough that opens the alerts page by URL and confirms its data and controls render.

## Sender-domain and email sequence
- Email status currently reports no sender domain and no email setup recorded. The mailbox address previously provided is not itself a sender domain. Do not assume ownership of its domain or invent DNS values.
- After approval, open Lovable’s sender-domain setup flow. You enter a domain you control; I’ll walk you through copying the exact records it generates into that domain’s DNS provider and checking verification. Do not copy the current app wizard’s illustrative/static record values as authoritative; remove or clearly mark them so they cannot be mistaken for assigned records.
- Once the domain is verified, complete the built-in app-email setup and verify the existing booking-confirmation and export-finished/failed templates and triggers rather than duplicating them. Confirm failed email delivery remains best-effort and does not undo a booking or security-sync response.
- Only after verification, send the requested real test to `alvo4b1@gmail.com`; admin alerts remain directed to `alvo4breezy@gmail.com`. Report delivery only if the send result confirms it.

## Technical safeguards
- Server-side alert reads and writes must independently check the caller’s admin role before privileged access; preserve the `/app` browser-session guard and do not weaken RLS or grants. No new alert-settings migration is expected because the existing settings table and admin policies are present.
- Preserve the existing formula neutralization for CSV cells and headers, including JSON-derived columns, and the single-use/expiry checks on signed downloads. Use existing authenticated server-function and route patterns; do not expose service credentials or alter generated integration files.
