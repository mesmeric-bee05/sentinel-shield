# ApexCare alerts, truthful booking, exports, and sender email

## Delivery sequence
1. Verify the current typecheck and preview diagnostics; repair any remaining alert-related errors before building the page.
2. Add `/app/admin/alerts` and its admin navigation link. Reuse the existing `admin_alert_settings` table to manage the alert recipient, spike window, and threshold. Show recent bookings and security-sync failures/spikes with refresh, loading, empty, error, and insufficient-permission states. The server functions must verify the caller's admin role; direct typed URLs must continue to work.
3. Polish the admin operations dashboard and booking experience: remove or replace the dashboard's fixed/random metrics with real data or an honest unavailable state; refine provider discovery, booking confirmation, patient appointments, and admin bookings for clear availability, accessible controls, and useful error/retry states. Do not present an unverified time as the next available slot or claim an email was sent unless delivery is confirmed.
4. Verify the findings export end to end as an authorized admin: queue a real CSV job, watch its actual status/progress, create and redeem its expiring single-use download link, and confirm the response opens as plain CSV text. Run the existing hostile JSON-to-CSV formula-injection regression and extend it only for uncovered inputs. Route export search through the existing `ilikeTerm()` helper.
5. Complete sender-domain setup only for a domain the user controls. Open the official setup flow, use only the exact DNS records it generates, guide the user through entering them at their provider, and wait for verification. After verification, configure any missing app-email infrastructure, reuse the existing booking-confirmation and export-finished/failed templates and triggers, then send one real test to `alvo4breezy@gmail.com` and report only the confirmed result.
6. Validate with focused alert/export/CSV/security tests, required project regression suites, typecheck/build diagnostics, a preview walkthrough of alerts/dashboard/booking pages, and a security scan. If authenticated admin access, findings data, domain ownership, DNS changes, or verification are unavailable, report the exact blocked step rather than simulating success.

## Visual direction
Apply the requested UI-UX Pro Max principles within ApexCare's existing design tokens: clinical clarity, scannable status hierarchy, consistent spacing, keyboard access, and reduced-motion support. Keep the work focused on the admin dashboard and booking screens; avoid a broad redesign or new visual system.

## Technical safeguards
- The existing alert-settings migration already defines admin-only RLS policies and grants; reuse it without weakening access. Every alert read/write must independently verify admin authorization server-side.
- Preserve the `/app` browser-session guard and ensure the new page has unique app-specific head metadata.
- Keep booking, export, and sync notifications best-effort so an email failure cannot undo a booking or fail a sync response.
- Preserve CSV neutralization for every header and cell, including JSON-derived values, plus signed-link expiry and single-use checks. Do not create hostile values in production data.
- Use `alvo4breezy@gmail.com` for the real test requested in this message, superseding the earlier stored test-send destination; keep admin alert emails directed there as well.
- The project currently has no sender domain or app-email setup. An email address is not a DNS domain; do not invent records, configure an assumed domain, or claim delivery before the chosen domain verifies.