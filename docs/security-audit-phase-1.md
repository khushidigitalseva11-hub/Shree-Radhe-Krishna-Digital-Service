# Phase 1 — Security Foundation Audit

**Scope:** GitHub branch preparation only. This document does not authorize or perform live Supabase, DNS, Cloudflare, or GitHub Pages changes.

## Current architecture observed

- Static HTML/CSS/JavaScript hosted on GitHub Pages.
- Supabase Auth, Postgres, RPC functions, and Storage.
- Browser code uses the Supabase publishable key; no service-role key should be used in browser code.
- Payment proof bucket: `booking-payment-proofs` (private).
- Public booking flow depends on `create_booking_hold` and `submit_booking_payment`.
- Admin dashboard calls `is_admin`, `admin_get_all_bookings`, `admin_get_pending_payments`, and `admin_verify_booking_payment`.

## Supabase Security Advisor findings observed on 2026-12-13

1. `anon_security_definer_function_executable` — 2 functions:
   - `public.create_booking_hold(...)`
   - `public.submit_booking_payment(...)`
2. `authenticated_security_definer_function_executable` — 6 functions:
   - `public.admin_get_all_bookings()`
   - `public.admin_get_pending_payments()`
   - `public.admin_verify_booking_payment(uuid, boolean, text)`
   - `public.create_booking_hold(...)`
   - `public.is_admin()`
   - `public.submit_booking_payment(uuid, uuid, text, text)`
3. `auth_leaked_password_protection` — leaked password protection disabled.
4. `multiple_permissive_policies` — `public.services` has overlapping authenticated SELECT policies named `Admins manage services` and `Public can view active services`.

These are advisor findings, not proof of an active compromise.

## Important design distinction

- The two public booking RPCs are part of the anonymous customer booking path. Removing their `anon` EXECUTE grant or changing their security model without replacing the public flow could break bookings.
- Admin RPCs use `SECURITY DEFINER` to perform privileged reads/writes. Their bodies must enforce an authenticated Admin role check before returning or changing private data. Keep the `role='admin'` check; test every function with an ordinary authenticated account before changing grants.
- `is_admin()` is used by the frontend and RLS policies. Do not revoke its required execution access without replacing those dependencies.
- The services policy overlap should be reviewed for exact policy semantics before consolidation. Do not drop a policy merely to silence the linter.

## Read-only audit checklist

- [ ] Capture current function definitions and EXECUTE grants.
- [ ] Capture table and Storage RLS policies.
- [ ] Confirm all exposed tables have RLS enabled.
- [ ] Confirm the payment-proof bucket is private.
- [ ] Confirm Admin RPC bodies reject non-admin users.
- [ ] Confirm no service-role or secret API key is committed to browser code.
- [ ] Record Supabase Advisor results after any approved database change.

## Remediation plan — requires separate approval for live changes

### A. Auth password protection
Enable leaked-password protection in Supabase Auth settings. This is a project setting, not a static website code change. Check existing sign-in behavior and communicate any password reset implications before enabling.

### B. RPC permissions
Prepare a function-by-function privilege matrix. Prefer least-privilege grants, but preserve anonymous execution only for the customer booking endpoints that genuinely require it. For admin endpoints, verify role checks and test denial paths. Consider moving sensitive operations behind Edge Functions only as a separately designed migration with an end-to-end replacement test.

### C. RLS policies
Review the two services SELECT policies and their effective predicate. Consolidate only if the resulting access behavior is identical for anon, ordinary authenticated users, and Admins.

### D. Bot protection
Cloudflare Turnstile requires a site key and secret key. The secret must be stored only in Supabase Edge Function secrets, never in browser JavaScript or Git. No Turnstile verification is activated by this branch.

### E. Backups and deployment safety
Keep database backups outside the public Pages artifact where possible. Current Pages workflow uploads the repository root, so review whether backup SQL files should be moved to a private location before a future approved production change. Do not delete or move existing backup files without a separately reviewed change.

## Verification status

- GitHub branch created from `main`.
- Supabase project was observed as `ACTIVE_HEALTHY`.
- Current tables observed with RLS enabled: customers, services, bookings, orders, payments, admin_users.
- No Edge Functions were present at audit time.
- Live database, Auth settings, DNS, and website deployment were not changed by this branch.
- Browser end-to-end booking, payment upload, and Admin flows remain to be tested.
