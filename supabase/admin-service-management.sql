-- APPLIED to the live Supabase project on 2026-12-13.
-- Migration: admin_service_management_availability
-- Adds Admin-managed service metadata and date-window validation.
-- No existing service, booking, customer, or payment rows were deleted.
ALTER TABLE public.services
  ADD COLUMN IF NOT EXISTS icon text NOT NULL DEFAULT '📋',
  ADD COLUMN IF NOT EXISTS english_name text,
  ADD COLUMN IF NOT EXISTS category text NOT NULL DEFAULT 'online',
  ADD COLUMN IF NOT EXISTS is_featured boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS required_documents jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS available_from date,
  ADD COLUMN IF NOT EXISTS available_until date;

ALTER TABLE public.services
  ADD CONSTRAINT services_valid_availability_window
  CHECK (available_from IS NULL OR available_until IS NULL OR available_until >= available_from);

CREATE OR REPLACE FUNCTION public.create_booking_hold(
  p_full_name text, p_mobile text, p_booking_date date, p_booking_time time,
  p_service_id uuid DEFAULT NULL, p_email text DEFAULT NULL, p_notes text DEFAULT NULL
)
RETURNS TABLE(booking_id uuid, booking_access_token uuid, hold_expires_at timestamptz, message text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE
  v_customer_id uuid;
  v_booking_id uuid;
  v_token uuid;
  v_expiry timestamptz;
  v_count integer;
  v_service public.services%ROWTYPE;
BEGIN
  IF NULLIF(btrim(p_full_name),'') IS NULL OR NULLIF(btrim(p_mobile),'') IS NULL THEN
    RAISE EXCEPTION 'Name and mobile are required';
  END IF;
  IF p_booking_date IS NULL OR p_booking_date < (now() AT TIME ZONE 'Asia/Kolkata')::date THEN
    RAISE EXCEPTION 'Past dates are not allowed';
  END IF;
  IF p_booking_time IS NULL OR p_booking_time < time '12:00' OR p_booking_time > time '21:00'
     OR date_part('minute',p_booking_time) NOT IN (0,30) OR date_part('second',p_booking_time)<>0 THEN
    RAISE EXCEPTION 'Choose a half-hour slot between 12:00 and 21:00';
  END IF;
  SELECT * INTO v_service FROM public.services s
   WHERE s.id=p_service_id AND s.is_active=true FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Selected service is unavailable'; END IF;
  IF v_service.available_from IS NOT NULL AND p_booking_date < v_service.available_from THEN
    RAISE EXCEPTION 'This service is not available yet';
  END IF;
  IF v_service.available_until IS NOT NULL AND p_booking_date > v_service.available_until THEN
    RAISE EXCEPTION 'Service availability period has ended';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_booking_date::text,0));
  UPDATE public.bookings b SET status='expired'
   WHERE b.booking_date=p_booking_date AND b.status='pending'
     AND b.hold_expires_at IS NOT NULL AND b.hold_expires_at<=now();

  SELECT count(*) INTO v_count FROM public.bookings b
   WHERE b.booking_date=p_booking_date
     AND (b.status IN ('payment_submitted','confirmed')
       OR (b.status='pending' AND b.hold_expires_at>now()));
  IF v_count>=15 THEN RAISE EXCEPTION 'Daily booking limit reached'; END IF;

  IF EXISTS (SELECT 1 FROM public.bookings b
    WHERE b.booking_date=p_booking_date AND b.booking_time=p_booking_time
      AND (b.status IN ('payment_submitted','confirmed')
        OR (b.status='pending' AND b.hold_expires_at>now()))) THEN
    RAISE EXCEPTION 'Slot already booked';
  END IF;

  INSERT INTO public.customers(full_name,mobile,email)
  VALUES(btrim(p_full_name),btrim(p_mobile),NULLIF(btrim(p_email),'')) RETURNING id INTO v_customer_id;

  v_expiry:=now()+interval '10 minutes';
  INSERT INTO public.bookings(customer_id,service_id,booking_date,booking_time,status,notes,hold_expires_at)
  VALUES(v_customer_id,p_service_id,p_booking_date,p_booking_time,'pending',p_notes,v_expiry)
  RETURNING id,public.bookings.booking_access_token INTO v_booking_id,v_token;
  RETURN QUERY SELECT v_booking_id,v_token,v_expiry,'Booking held for 10 minutes'::text;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_verify_booking_payment(
  p_payment_id uuid, p_approve boolean, p_rejection_reason text DEFAULT NULL
)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_booking public.bookings%ROWTYPE;
  v_count integer;
BEGIN
  IF NOT COALESCE((SELECT public.is_admin()),false) THEN RAISE EXCEPTION 'Admin access required'; END IF;
  IF NOT p_approve AND NULLIF(btrim(p_rejection_reason),'') IS NULL THEN
    RAISE EXCEPTION 'Rejection reason is required';
  END IF;
  SELECT * INTO v_payment FROM public.payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND OR v_payment.status<>'pending' OR v_payment.booking_id IS NULL THEN
    RAISE EXCEPTION 'Pending booking payment not found';
  END IF;
  SELECT * INTO v_booking FROM public.bookings WHERE id=v_payment.booking_id FOR UPDATE;
  IF NOT FOUND OR v_booking.status<>'payment_submitted' THEN RAISE EXCEPTION 'Booking is not awaiting verification'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_booking.booking_date::text,0));
  IF p_approve THEN
    SELECT count(*) INTO v_count FROM public.bookings b
     WHERE b.booking_date=v_booking.booking_date AND b.status IN ('pending','payment_submitted','confirmed')
       AND b.id<>v_booking.id AND (b.status<>'pending' OR b.hold_expires_at>now());
    IF v_count>=15 THEN RAISE EXCEPTION 'Daily booking limit reached'; END IF;
    IF EXISTS (SELECT 1 FROM public.bookings b WHERE b.booking_date=v_booking.booking_date
      AND b.booking_time=v_booking.booking_time AND b.id<>v_booking.id
      AND (b.status IN ('payment_submitted','confirmed') OR (b.status='pending' AND b.hold_expires_at>now()))) THEN
      RAISE EXCEPTION 'Slot already booked';
    END IF;
    UPDATE public.payments SET status='verified',verified_at=now(),verified_by=(SELECT auth.uid()) WHERE id=p_payment_id;
    UPDATE public.bookings SET status='confirmed' WHERE id=v_booking.id;
    RETURN 'Payment verified. Booking confirmed.';
  ELSE
    UPDATE public.payments SET status='rejected',verified_at=now(),verified_by=(SELECT auth.uid()),
      rejection_reason=btrim(p_rejection_reason) WHERE id=p_payment_id;
    UPDATE public.bookings SET status='cancelled' WHERE id=v_booking.id;
    RETURN 'Payment rejected. Booking cancelled.';
  END IF;
END;
$function$;
