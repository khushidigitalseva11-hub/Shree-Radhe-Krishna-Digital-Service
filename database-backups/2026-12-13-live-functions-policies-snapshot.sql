-- READ-ONLY SNAPSHOT: live Supabase function and RLS policy definitions
-- Captured 2026-12-13 before any live database changes.
-- This file is a preservation record, not an automatic migration.

-- FUNCTIONS (exact live definitions captured from pg_get_functiondef)

CREATE OR REPLACE FUNCTION public.is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.admin_users
    WHERE user_id = (SELECT auth.uid())
  );
$function$;

CREATE OR REPLACE FUNCTION public.admin_get_all_bookings()
 RETURNS TABLE(booking_id uuid, customer_name text, mobile text, service_name text, booking_date date, booking_time time without time zone, booking_status text, payment_status text, amount numeric, utr_number text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.admin_users a
    WHERE a.user_id=(SELECT auth.uid()) AND a.role='admin'
  ) THEN
    RAISE EXCEPTION 'Admin access required';
  END IF;

  RETURN QUERY
  SELECT b.id,c.full_name,c.mobile,s.service_name,b.booking_date,b.booking_time,b.status,
         p.status,p.amount,p.utr_number
  FROM public.bookings b
  JOIN public.customers c ON c.id=b.customer_id
  LEFT JOIN public.services s ON s.id=b.service_id
  LEFT JOIN LATERAL (
    SELECT py.status,py.amount,py.utr_number
    FROM public.payments py WHERE py.booking_id=b.id
    ORDER BY py.created_at DESC LIMIT 1
  ) p ON true
  ORDER BY b.booking_date DESC,b.booking_time DESC;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_get_pending_payments()
 RETURNS TABLE(payment_id uuid, booking_id uuid, customer_name text, mobile text, service_name text, booking_date date, booking_time time without time zone, amount numeric, utr_number text, screenshot_path text, submitted_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF NOT COALESCE((SELECT public.is_admin()), FALSE) THEN
    RAISE EXCEPTION 'Admin access required';
  END IF;

  RETURN QUERY
  SELECT p.id,b.id,c.full_name,c.mobile,s.service_name,b.booking_date,b.booking_time,
         p.amount,p.utr_number,p.screenshot_path,p.created_at
  FROM public.payments p
  JOIN public.bookings b ON b.id=p.booking_id
  JOIN public.customers c ON c.id=b.customer_id
  LEFT JOIN public.services s ON s.id=b.service_id
  WHERE p.status='pending'
  ORDER BY p.created_at ASC;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_verify_booking_payment(p_payment_id uuid, p_approve boolean, p_rejection_reason text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_payment public.payments%ROWTYPE;
  v_booking public.bookings%ROWTYPE;
  v_count integer;
BEGIN
  IF NOT COALESCE((SELECT public.is_admin()),false) THEN
    RAISE EXCEPTION 'Admin access required';
  END IF;
  SELECT * INTO v_payment FROM public.payments WHERE id=p_payment_id FOR UPDATE;
  IF NOT FOUND OR v_payment.status<>'pending' OR v_payment.booking_id IS NULL THEN
    RAISE EXCEPTION 'Pending booking payment not found';
  END IF;
  SELECT * INTO v_booking FROM public.bookings WHERE id=v_payment.booking_id FOR UPDATE;
  IF NOT FOUND OR v_booking.status<>'payment_submitted' THEN
    RAISE EXCEPTION 'Booking is not awaiting verification';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(v_booking.booking_date::text,0));

  IF p_approve THEN
    SELECT count(*) INTO v_count FROM public.bookings b
    WHERE b.booking_date=v_booking.booking_date
      AND b.status IN ('pending','payment_submitted','confirmed')
      AND b.id<>v_booking.id
      AND (b.status<>'pending' OR b.hold_expires_at>now());
    IF v_count>=15 THEN RAISE EXCEPTION 'Daily booking limit reached'; END IF;

    IF EXISTS (
      SELECT 1 FROM public.bookings b
      WHERE b.booking_date=v_booking.booking_date
        AND b.booking_time=v_booking.booking_time
        AND b.id<>v_booking.id
        AND (b.status IN ('payment_submitted','confirmed')
          OR (b.status='pending' AND b.hold_expires_at>now()))
    ) THEN RAISE EXCEPTION 'Slot already booked'; END IF;

    UPDATE public.payments SET status='verified',verified_at=now(),verified_by=(SELECT auth.uid())
    WHERE id=p_payment_id;
    UPDATE public.bookings SET status='confirmed' WHERE id=v_booking.id;
    RETURN 'Payment verified. Booking confirmed.';
  ELSE
    UPDATE public.payments SET status='rejected',verified_at=now(),verified_by=(SELECT auth.uid()),
      rejection_reason=p_rejection_reason WHERE id=p_payment_id;
    UPDATE public.bookings SET status='cancelled' WHERE id=v_booking.id;
    RETURN 'Payment rejected. Booking cancelled.';
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_booking_hold(p_full_name text, p_mobile text, p_booking_date date, p_booking_time time without time zone, p_service_id uuid DEFAULT NULL::uuid, p_email text DEFAULT NULL::text, p_notes text DEFAULT NULL::text)
 RETURNS TABLE(booking_id uuid, booking_access_token uuid, hold_expires_at timestamp with time zone, message text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_customer_id uuid;
  v_booking_id uuid;
  v_token uuid;
  v_expiry timestamptz;
  v_count integer;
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
  IF p_service_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.services s WHERE s.id=p_service_id AND s.is_active=true
  ) THEN
    RAISE EXCEPTION 'Selected service is unavailable';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_booking_date::text,0));

  UPDATE public.bookings b
  SET status='expired'
  WHERE b.booking_date=p_booking_date AND b.status='pending'
    AND b.hold_expires_at IS NOT NULL AND b.hold_expires_at<=now();

  SELECT count(*) INTO v_count FROM public.bookings b
  WHERE b.booking_date=p_booking_date
    AND (b.status IN ('payment_submitted','confirmed')
      OR (b.status='pending' AND b.hold_expires_at>now()));
  IF v_count>=15 THEN RAISE EXCEPTION 'Daily booking limit reached'; END IF;

  IF EXISTS (
    SELECT 1 FROM public.bookings b
    WHERE b.booking_date=p_booking_date AND b.booking_time=p_booking_time
      AND (b.status IN ('payment_submitted','confirmed')
        OR (b.status='pending' AND b.hold_expires_at>now()))
  ) THEN
    RAISE EXCEPTION 'Slot already booked';
  END IF;

  INSERT INTO public.customers(full_name,mobile,email)
  VALUES(btrim(p_full_name),btrim(p_mobile),NULLIF(btrim(p_email),''))
  RETURNING id INTO v_customer_id;

  v_expiry:=now()+interval '10 minutes';
  INSERT INTO public.bookings(customer_id,service_id,booking_date,booking_time,status,notes,hold_expires_at)
  VALUES(v_customer_id,p_service_id,p_booking_date,p_booking_time,'pending',p_notes,v_expiry)
  RETURNING id,public.bookings.booking_access_token INTO v_booking_id,v_token;

  RETURN QUERY SELECT v_booking_id,v_token,v_expiry,'Booking held for 10 minutes'::text;
END;
$function$;

CREATE OR REPLACE FUNCTION public.submit_booking_payment(p_booking_id uuid, p_access_token uuid, p_utr_number text, p_screenshot_path text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_booking public.bookings%ROWTYPE;
  v_amount NUMERIC(10,2);
BEGIN
  SELECT * INTO v_booking
  FROM public.bookings
  WHERE id=p_booking_id AND booking_access_token=p_access_token
  FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'Invalid booking details'; END IF;
  IF v_booking.status<>'pending' OR v_booking.hold_expires_at<=NOW() THEN
    RAISE EXCEPTION 'Booking hold expired or unavailable';
  END IF;
  IF NULLIF(TRIM(p_utr_number),'') IS NULL OR NULLIF(TRIM(p_screenshot_path),'') IS NULL THEN
    RAISE EXCEPTION 'UTR and screenshot are required';
  END IF;

  SELECT service_charge INTO v_amount FROM public.services
  WHERE id=v_booking.service_id AND is_active=TRUE;
  IF NOT FOUND OR v_amount<=0 THEN RAISE EXCEPTION 'Valid service charge not found'; END IF;

  IF EXISTS (SELECT 1 FROM public.payments
    WHERE booking_id=p_booking_id AND status IN ('pending','verified')) THEN
    RAISE EXCEPTION 'Payment already submitted';
  END IF;

  INSERT INTO public.payments(booking_id,amount,utr_number,screenshot_path,status)
  VALUES(p_booking_id,v_amount,TRIM(p_utr_number),TRIM(p_screenshot_path),'pending');

  UPDATE public.bookings SET status='payment_submitted',payment_submitted_at=NOW()
  WHERE id=p_booking_id;

  RETURN 'Payment submitted for admin verification';
END;
$function$;

CREATE OR REPLACE FUNCTION public.expire_unpaid_bookings()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE v_count integer;
BEGIN
  UPDATE public.bookings AS b
     SET status='expired'
   WHERE b.status='pending'
     AND b.hold_expires_at IS NOT NULL
     AND b.hold_expires_at<=now();
  GET DIAGNOSTICS v_count=ROW_COUNT;
  RETURN v_count;
END;
$function$;

-- RLS POLICIES: exact captured predicates (policy names retained)

CREATE POLICY "Admin can view own record" ON public.admin_users
 FOR SELECT TO authenticated USING (user_id=(SELECT auth.uid()));

CREATE POLICY "Admin manages bookings" ON public.bookings
 FOR ALL TO authenticated
 USING ((SELECT public.is_admin()))
 WITH CHECK ((SELECT public.is_admin()));

CREATE POLICY "Admin manages customers" ON public.customers
 FOR ALL TO authenticated
 USING ((SELECT public.is_admin()))
 WITH CHECK ((SELECT public.is_admin()));

CREATE POLICY "Admins read booking payment proof" ON storage.objects
 FOR SELECT TO authenticated
 USING (bucket_id='booking-payment-proofs' AND EXISTS (
   SELECT 1 FROM public.admin_users a
   WHERE a.user_id=(SELECT auth.uid()) AND a.role='admin'
 ));

CREATE POLICY "Customers upload booking payment proof" ON storage.objects
 FOR INSERT TO anon, authenticated
 WITH CHECK (
   bucket_id='booking-payment-proofs'
   AND split_part(name,'/',1) ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   AND lower(storage.extension(name))=ANY(ARRAY['jpg','jpeg','png','webp','heic'])
 );

CREATE POLICY "Admin manages orders" ON public.orders
 FOR ALL TO authenticated
 USING ((SELECT public.is_admin()))
 WITH CHECK ((SELECT public.is_admin()));

CREATE POLICY "Admin manages payments" ON public.payments
 FOR ALL TO authenticated
 USING ((SELECT public.is_admin()))
 WITH CHECK ((SELECT public.is_admin()));

CREATE POLICY "Admins manage services" ON public.services
 FOR ALL TO authenticated
 USING (EXISTS (SELECT 1 FROM public.admin_users a
   WHERE a.user_id=(SELECT auth.uid()) AND a.role='admin'))
 WITH CHECK (EXISTS (SELECT 1 FROM public.admin_users a
   WHERE a.user_id=(SELECT auth.uid()) AND a.role='admin'));

CREATE POLICY "Public can view active services" ON public.services
 FOR SELECT TO anon, authenticated USING (is_active=true);

-- EXECUTE ACL snapshot:
-- is_admin(): authenticated, service_role, postgres
-- admin_get_all_bookings(): authenticated, service_role, postgres
-- admin_get_pending_payments(): authenticated, service_role, postgres
-- admin_verify_booking_payment(uuid,boolean,text): authenticated, service_role, postgres
-- create_booking_hold(...): anon, authenticated, service_role, postgres
-- submit_booking_payment(uuid,uuid,text,text): anon, authenticated, service_role, postgres
-- expire_unpaid_bookings(): service_role, postgres
