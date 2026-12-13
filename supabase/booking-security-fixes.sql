-- Prepared migration for live approval. NOT EXECUTED.
-- No rows are deleted or truncated. Existing RLS policies and grants are preserved.
-- Pre-change definitions are preserved in database-backups/2026-12-13-live-functions-policies-snapshot.sql.

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.admin_users
    WHERE user_id = (SELECT auth.uid())
      AND role = 'admin'
  );
$function$;

CREATE OR REPLACE FUNCTION public.submit_booking_payment(
  p_booking_id uuid,
  p_access_token uuid,
  p_utr_number text,
  p_screenshot_path text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_booking public.bookings%ROWTYPE;
  v_amount numeric(10,2);
  v_existing public.payments%ROWTYPE;
BEGIN
  SELECT *
    INTO v_booking
    FROM public.bookings
   WHERE id = p_booking_id
     AND booking_access_token = p_access_token
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invalid booking details';
  END IF;

  -- Safe retry if the first RPC committed but the browser did not receive its response.
  IF v_booking.status = 'payment_submitted' THEN
    SELECT *
      INTO v_existing
      FROM public.payments
     WHERE booking_id = p_booking_id
       AND status = 'pending'
     ORDER BY created_at DESC
     LIMIT 1;

    IF FOUND
       AND lower(trim(coalesce(v_existing.utr_number,''))) = lower(trim(coalesce(p_utr_number,''))) THEN
      RETURN 'Payment was already submitted and is awaiting Admin verification';
    END IF;

    RAISE EXCEPTION 'Payment has already been submitted for this booking';
  END IF;

  IF v_booking.status <> 'pending'
     OR v_booking.hold_expires_at IS NULL
     OR v_booking.hold_expires_at <= now() THEN
    RAISE EXCEPTION 'Booking hold expired or unavailable';
  END IF;

  IF NULLIF(trim(p_utr_number), '') IS NULL
     OR NULLIF(trim(p_screenshot_path), '') IS NULL THEN
    RAISE EXCEPTION 'UTR and screenshot are required';
  END IF;

  -- Proof must be an uploaded object in the private bucket under this booking's UUID folder.
  IF split_part(trim(p_screenshot_path), '/', 1) <> p_booking_id::text THEN
    RAISE EXCEPTION 'Payment proof path does not match this booking';
  END IF;

  IF lower(storage.extension(trim(p_screenshot_path))) NOT IN ('jpg','jpeg','png','webp','heic')
     OR NOT EXISTS (
       SELECT 1
       FROM storage.objects o
       WHERE o.bucket_id = 'booking-payment-proofs'
         AND o.name = trim(p_screenshot_path)
     ) THEN
    RAISE EXCEPTION 'Valid uploaded payment screenshot not found';
  END IF;

  SELECT service_charge
    INTO v_amount
    FROM public.services
   WHERE id = v_booking.service_id
     AND is_active = true;

  IF NOT FOUND OR v_amount <= 0 THEN
    RAISE EXCEPTION 'Valid service charge not found';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.payments
    WHERE booking_id = p_booking_id
      AND status IN ('pending','verified')
  ) THEN
    RAISE EXCEPTION 'Payment already submitted';
  END IF;

  INSERT INTO public.payments (
    booking_id, amount, utr_number, screenshot_path, status
  )
  VALUES (
    p_booking_id, v_amount, trim(p_utr_number), trim(p_screenshot_path), 'pending'
  );

  UPDATE public.bookings
     SET status = 'payment_submitted',
         payment_submitted_at = now()
   WHERE id = p_booking_id;

  RETURN 'Payment submitted for admin verification';
END;
$function$;

-- The existing policies already restrict customer table reads and private proof reads.
-- They continue to call public.is_admin(), now with an explicit role='admin' check.
-- Admin RPCs keep their in-function authorization checks and existing authenticated grants.
-- create_booking_hold / submit_booking_payment remain available to anon for public bookings,
-- with booking UUID + private access token validation.
