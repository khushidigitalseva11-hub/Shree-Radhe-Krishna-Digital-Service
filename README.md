# શ્રી રાધે કૃષ્ણ ડિજિટલ સર્વિસ — Website & Booking

## Files
- `index.html`: મુખ્ય ગુજરાતી વેબસાઇટ, સર્વિસ બુકિંગ, UPI પેમેન્ટ પુરાવો અને PVC કાર્ડ ઓર્ડર.
- `admin/index.html`: Admin login, બુકિંગ યાદી, private payment proof preview, Approve/Reject અને rejection WhatsApp message.\n- `admin/services.html`: Admin-only service catalogue management (add/edit, price, documents, category, active/featured, availability dates).\n- `supabase/admin-service-management.sql`: applied migration for service metadata/date rules and mandatory rejection reason.
- `data.json`: હાલના સર્વિસ નામ, ભાવ, જરૂરી દસ્તાવેજો, PVC કાર્ડ અને UPI વિગતો.
- `logo.png`, `payment-qr.png`: હાલના assets.
- `database-backups/2026-12-13-live-functions-policies-snapshot.sql`: live Supabase functions અને RLS policies નો ફેરફાર પહેલાંનો snapshot.
- `supabase/booking-security-fixes.sql`: Supabase પર લાગુ કરેલી SQL migration નો source.

## Current architecture
- Hosting: GitHub Pages.
- Frontend: plain HTML, CSS અને JavaScript.
- Backend/Auth/Database/Storage: Supabase.
- Payment: UPI QR; customer enters UTR and uploads proof; Admin verifies actual bank credit before approval.

## Booking rules
- એક booking માં એક service.
- Appointment slots: 12:00 PM થી 9:00 PM, દર 30 મિનિટે.
- 10-minute unpaid booking hold.
- Maximum 15 active bookings per date.
- Duplicate active date/time is blocked by the database unique index.
- A booking with submitted payment proof remains in `payment_submitted` until Admin approves or rejects it; the unpaid-hold cleanup only expires `pending` bookings.
- Payment screenshot is checked for allowed image MIME type and maximum 5 MB before creating the booking hold.
- If upload or payment registration fails, the browser session retains the same booking token and screenshot path (when uploaded) to allow retry during the hold window.

## Admin security
- Admin pages call `is_admin()` after login and reject signed-in users without the Admin role.
- Admin RPC functions perform server-side Admin checks. Do not rely on hiding the dashboard as authorization.
- Payment proof bucket is private; customers upload, only Admin policy allows reads.
- Never put a Supabase service-role or secret key in browser code. The publishable key is expected to be public and is protected by RLS and function checks.

## Database deployment status
- Applied to the live Supabase project on 2026-12-13 as migration `20261213032906_booking_security_admin_and_payment_proof_validation`.
- Updated `is_admin()` to require `role='admin'`.
- Updated `submit_booking_payment()` with booking-token, hold-expiry, proof-object/path validation, and safe idempotent retry.
- Existing RLS policies and grants were retained; all five core public tables remain RLS-enabled.
- Pre-change function and policy definitions are preserved in the snapshot file above.

## Website deployment
- The approved maintenance changes have been merged into `main`.
- Confirm the GitHub Pages deployment completes, then perform the manual booking/admin checklist below.

## Testing checklist
1. Open all website sections and verify navigation and mobile layout.
2. Check all 18 service names against Supabase `services.service_name`.
3. Submit a booking with no payment and confirm 10-minute hold behavior.
4. Submit paid booking with valid JPG/PNG/WebP/HEIC proof no larger than 5 MB.
5. Try an unsupported file and a file over 5 MB; no hold should be created.
6. Simulate upload/payment registration failure and retry the same slot before the hold expires.
7. Confirm duplicate active slot and 16th daily booking are rejected.
8. Confirm submitted-payment booking is not expired by the cleanup job.
9. Test Admin login, pending payment list, proof viewing, Approve and Reject.
10. Confirm non-admin authenticated account cannot access Admin RPC data.

Note: Live browser booking, storage upload, and Admin approval/rejection flows have not yet been integration-tested.


## Admin service management (feature branch)
- New Admin-only service manager can add/edit services, prices, English/Gujarati names, icons, categories, required documents, featured visibility, active state, and date windows.
- Public catalogue overlays active Supabase services on the existing data.json catalogue; the legacy catalogue remains the fallback if the database schema/migration is not yet applied.
- Booking selector checks the selected service date window; the database function also enforces it to prevent direct-call bypass.
- Payment rejection requires a reason and prepares a WhatsApp message for the customer.
- Migration source: `supabase/admin-service-management.sql`. Applied to live Supabase on 2026-12-13 after approval as `admin_service_management_availability`.
- Changes are isolated on `feature/admin-service-management-2026-12-13`; not merged or published.


## Live database migration verification (2026-12-13)
- Added service metadata columns: icon, English name, category, featured flag, required documents, available-from and available-until dates.
- Updated `create_booking_hold` to enforce the service availability window server-side while retaining the 10-minute hold, 15/day limit and duplicate-slot check.
- Updated `admin_verify_booking_payment` to require a rejection reason and retain the existing Admin check and booking/payment status transitions.
- Verified new columns, updated function definitions and existing service RLS policies after migration.
- No existing data rows were deleted. Browser end-to-end testing remains pending.
