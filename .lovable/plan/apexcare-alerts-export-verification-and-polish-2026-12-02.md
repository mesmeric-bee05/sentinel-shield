# ApexCare alerts, export verification, and polish

## Work
1. Fix the two reported TypeScript issues in the alert helper and security-sync email template, then confirm the preview compiles.
2. Add `/app/admin/alerts` with booking and sync-spike activity plus editable alert email, spike window, and threshold. Add admin navigation and clear loading, save, error, and permission-denied states. Reuse the existing settings table; enforce admin authorization in every server function.
3. Verify booking, export-complete/failure, and sync-spike notification behavior, including threshold and idempotency rules. Add focused regression coverage where missing, and preserve best-effort delivery so notification failures cannot break bookings, exports, or sync responses.
4. Run a real security-findings export when an authenticated admin session and data are available. Follow job progress, redeem the single-use signed download, and inspect its CSV. The existing hostile JSON-to-CSV test already covers formula-like values and headers; run it and extend only uncovered cases.
5. Apply focused visual and accessibility polish across patient and admin screens using existing design tokens, clear clinical/operational hierarchy, purposeful motion, and reduced-motion support.
6. Run focused and full tests, typecheck/build, preview walkthroughs of alerts and exports, and the security checks. Report any live verification that cannot be completed without inventing results.

## Sender email dependency
The supplied `bobitlmr127024@spu.ac.ke` is an email address, not a sender domain. Do not configure DNS, claim delivery, or send a test message on that basis. Once an owned sender domain is available, use the platform setup flow and guide DNS changes with only the exact records it provides; then test delivery to the saved test recipient.

## Technical approach
Keep the existing TanStack Start architecture and authenticated server-function patterns. Preserve RLS and admin-role checks, use the existing export sanitizers and signed-download flow, and do not add a second settings table or weaken email protections.