# SRK Manual UPI Payment Verification – Phase 1

## What is included
- PostgreSQL schema and RLS policies
- Private `payment-proofs` storage bucket (JPG/PNG/PDF, max 5 MB)
- Public-read / admin-write `payment-qr` bucket
- Edge Functions:
  - `create-order`
  - `submit-payment`
  - `admin-list-payments`
  - `admin-verify-payment`
- Basic Admin Dashboard at `admin/index.html`

## Important limitations
This is a backend starter package, not yet connected to the live GitHub Pages website or a live Supabase project.
The admin verification function records the admin's attestation that they checked the bank/merchant statement. It cannot independently query a bank account.
Never approve based only on a screenshot or customer-entered UTR.
The current QR in the website should only be used if the account holder confirms it is the authorized business collection account.

## Setup
1. Create a Supabase project.
2. Open SQL Editor and run `supabase/migrations/202612120001_manual_payment_verification.sql`.
3. In Supabase Authentication, create an admin user with email/password.
4. Promote that user in SQL Editor (replace the UUID):
   ```sql
   update public.profiles set role = 'admin' where id = 'ADMIN-AUTH-USER-UUID';
   ```
5. In Project Settings -> API, copy Project URL and anon/public key. These are safe to use in the browser when RLS is correctly configured.
6. Set Edge Function secrets (never expose service role key in HTML):
   ```bash
   supabase secrets set SUPABASE_URL="https://YOUR_PROJECT.supabase.co"
   supabase secrets set SUPABASE_ANON_KEY="YOUR_ANON_KEY"
   supabase secrets set SUPABASE_SERVICE_ROLE_KEY="YOUR_SERVICE_ROLE_KEY"
   supabase secrets set ALLOWED_ORIGIN="https://khushidigitalseva11-hub.github.io"
   ```
7. Deploy functions:
   ```bash
   supabase functions deploy create-order
   supabase functions deploy submit-payment
   supabase functions deploy admin-list-payments
   supabase functions deploy admin-verify-payment
   ```
8. Publish `admin/index.html` to the site's `/admin/` path (or a separate protected deployment). It asks for Project URL + anon key and uses Supabase Auth. Do not put the service-role key there.
9. Before production, test using a small real payment and verify bank statement entries, duplicate UTR rejection, invalid files, unauthenticated admin calls, and RLS.

## Current payment settings
- UPI ID: `7202982766-2@okbizaxis`
- Payee shown in supplied QR: `Mr. Vasava Kaushik Kumar`
- QR file: `public/payment-qr.png` (copy the user's verified business QR here before deployment)

## Next integration step
The existing static website still needs to call `create-order` and `submit-payment`, then show the generated order number and payment status. Do this only after the Supabase project URL and anon key are supplied. The customer-facing website must never write `confirmed` status directly.
