# ApexCare — Alerts, Export Verification, and Product Polish

## Verified current state
- No sender domain is configured; email setup is `not_started`.
- The booking confirmation template and booking trigger already exist. Delivery cannot be verified until an owned sender domain is configured and verified.
- Admin booking and security-sync alert templates, the `admin_alert_settings` table, and their trigger paths exist. There is no `/app/admin/alerts` settings page yet.
- Export completion/failure notifications are already called for new and retried jobs. The export jobs page already includes progress, retry, and signed downloads.
- The alert helper and sync-spike email template still contain the unfinished typing issues described in the current task; the latest build status could not be read from observability logs.

## Work to complete
1. Repair the alert helper/template typing issues and confirm the preview compiles.
2. Build an admin-only Alerts page to view and save the alert email, spike window, and threshold. Add a clear admin navigation link and loading, save, error, and insufficient-permission states. Reuse the existing settings table; do not add another source of truth.
3. Verify booking, export-complete, export-failed, and security-sync spike email trigger paths. Add focused tests for outcome selection, idempotency, and spike thresholds; preserve best-effort delivery so email failures never break bookings or security-sync responses.
4. Run a real findings export through the existing jobs page, follow its progress, open its signed CSV download, and check formula neutralization. Test JSON-to-CSV conversion with formula-like fixture values, since live findings may not contain such values.
5. Apply the requested whole-app visual polish using the referenced UI/UX guidance: patient and admin surfaces, consistent design tokens, purposeful motion, and reduced-motion support. Avoid decorative 3D that obscures clinical or operational tasks.
6. Run relevant tests, the full available test suite, typecheck/build, a browser walkthrough of the Alerts and export flows, and a security scan; fix regressions found within this scope.

## Sender-domain dependency
The sender-domain question was skipped, so no domain will be purchased, provisioned, or configured on assumption. Email code can be completed and tested without delivery, but the requested real test email to `alvo4b1@gmail.com`, booking confirmations, and admin alerts cannot arrive until an owned domain is provided and its DNS verification completes. At that point, provide the exact records shown by setup and confirm delivery with a real send.

## Technical approach
Use the existing TanStack Start routes and authenticated server functions, enforce admin authorization on reads and writes, and preserve existing RLS. Do not expose secrets or weaken email-route protections. Use the existing CSV sanitization utilities and signed-download flow.
