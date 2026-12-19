# શ્રી રાધે કૃષ્ણ ડિજિટલ સર્વિસ — Website & Booking

## Files
- `index.html`: મુખ્ય ગુજરાતી વેબસાઇટ, સર્વિસ બુકિંગ, ગ્રાહક ડોક્યુમેન્ટ અપલોડ અને PVC કાર્ડ ઓર્ડર.
- `admin/index.html`: Admin login, બુકિંગ યાદી, ગ્રાહક દસ્તાવેજો જોવા / ડાઉનલોડ કરવા અને કામ પૂર્ણ થયા પછી ડિલીટ કરવા.
- `admin/services.html`: Admin-only service catalogue management (add/edit, price, documents, category, active/featured, availability dates).
- `supabase/admin-service-management.sql`: service metadata/date rules migration source.
- `data.json`: સર્વિસ નામ, ચાર્જ, જરૂરી દસ્તાવેજો અને PVC કાર્ડની વિગતો.
- `logo.png`: વેબસાઇટ લોગો.
- `database-backups/2026-12-13-live-functions-policies-snapshot.sql`: જૂના live Supabase functions અને RLS policies નો snapshot.
- `supabase/booking-security-fixes.sql`: booking security migration source.
- `supabase/remove-customer-online-payment-keep-bookings.sql`: confirmed-booking workflow and payment-free Admin booking RPC.

## Current architecture
- Hosting: GitHub Pages.
- Frontend: plain HTML, CSS અને JavaScript.
- Backend/Auth/Database/Storage: Supabase.
- Customer online payment: website પર ઉપલબ્ધ નથી. UPI QR, UPI ID, UTR અને payment screenshot collection દૂર કરેલ છે.
- Customer booking: website પર જ service, customer details, date અને time પસંદ કરીને booking submit થાય છે.
- Payment coordination: બુકિંગની પસંદ કરેલી તારીખે વ્યવસાય તરફથી ગ્રાહકનો સંપર્ક કરીને પેમેન્ટ અને આગળની પ્રક્રિયા નક્કી કરવામાં આવે છે.
- Historical payment rows and database records are retained; they are not deleted by this website update.

## Booking rules
- એક booking માં એક service.
- Appointment slots: 12:00 PM થી 9:00 PM, દર 30 મિનિટે.
- Booking submit થતાં જ database માં `confirmed` status સાથે નોંધાય છે; 10-minute unpaid hold લાગુ પડતો નથી.
- Maximum 15 bookings per date.
- Duplicate active date/time is blocked by the database.
- Customer documents are uploaded to the private `booking-customer-documents` storage bucket after booking submission.

## Admin security
- Admin pages call `is_admin()` after login and reject signed-in users without the Admin role.
- Admin RPC functions perform server-side Admin checks. Do not rely on hiding the dashboard as authorization.
- Customer document bucket is private; only authorized Admin policy allows reads.
- Never put a Supabase service-role or secret key in browser code. The publishable key is expected to be public and is protected by RLS and function checks.

## Database update
- `create_booking_hold()` now creates a durable confirmed booking with no expiry timestamp.
- Existing date/time validation, service availability checks, customer duplicate checks, 15-booking daily limit, booking reference and access token are retained.
- `admin_get_all_bookings()` no longer returns payment details to the Admin website.
- Historical payment tables, rows, storage objects, and payment RPCs have not been dropped as part of this UI change. Do not remove them without a separate backup/dependency review.
- The legacy payment migration snapshots remain for audit/history only.

## Testing checklist
1. Open all website sections and verify navigation and mobile layout.
2. Check all 18 service names and displayed service charges.
3. Submit a website booking and confirm it is saved with `confirmed` status and no expiry.
4. Confirm the 15/day limit and duplicate date/time protection.
5. Upload customer PDF/photo documents and verify Admin can view/download them.
6. Verify Admin login, booking list, WhatsApp contact link, document list and document deletion.
7. Confirm no UPI QR, UPI ID, UTR, payment screenshot or payment approval UI remains on customer/Admin pages.
8. Confirm non-admin authenticated account cannot access Admin RPC data.

Note: Live browser end-to-end testing of customer booking and Admin document workflows is still required after the branch is merged and deployed.
