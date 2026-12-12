# Shri Radhe Krishna Digital Service — Booking Hold Integration

## Included
- `index.html`: website with Supabase 10-minute booking hold integration.
- `data.json`: existing services and pricing data.
- `logo.png`: existing business logo.
- `payment-qr.png`: existing UPI QR image.

## Deploy
Upload these files to the same folder in your GitHub Pages repository, replacing the current `index.html` and keeping the asset names unchanged.

## What this version does
- Calls `public.create_booking_hold` when a customer submits a service booking.
- Uses the configured Supabase project URL and publishable key.
- Shows an error when the daily 15-booking cap is reached or the selected date/time is already held.
- Includes the booking reference in the WhatsApp message.
- The hold lasts 10 minutes and expires through the existing database cleanup routine.

## Important checks before publishing
1. Confirm `create_booking_hold` is executable by `anon` and `authenticated` (as previously granted).
2. Confirm `bookings` has `hold_expires_at`, `booking_access_token`, and the active-slot unique index.
3. Confirm the `services` table has `name`, `id`, and `is_active`. If service lookup does not match, the booking is still held with the selected service name stored in notes.
4. Test with a future date and a test customer. Then test the 16th booking and a duplicate date/time.
5. This update only creates the 10-minute hold. It does not yet submit payment proof to the payment-verification backend or confirm payment. Admin must still verify actual bank credit.

The Supabase publishable key is intended for browser use, but database security still depends on correct RLS policies and function permissions. Never put a service-role/secret key in website code.
