-- Remove online customer payment from the website while retaining historical payment data.
-- New customer bookings are durable and immediately confirmed; no 10-minute unpaid hold.
CREATE OR REPLACE FUNCTION public.create_booking_hold(
 p_full_name text,
 p_mobile text,
 p_booking_date date,
 p_booking_time time without time zone,
 p_service_id uuid DEFAULT NULL::uuid,
 p_email text DEFAULT NULL::text,
 p_notes text DEFAULT NULL::text
)
RETURNS TABLE(booking_id uuid, booking_access_token uuid, hold_expires_at timestamp with time zone, message text, booking_reference text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
declare
 v_customer_id uuid; v_booking_id uuid; v_token uuid; v_reference text; v_count integer;
 v_service public.services%rowtype; v_existing record;
begin
 if nullif(btrim(p_full_name),'') is null or nullif(btrim(p_mobile),'') is null then
  raise exception 'Name and mobile are required';
 end if;
 if p_booking_date is null or p_booking_date<(now() at time zone 'Asia/Kolkata')::date then
  raise exception 'Past dates are not allowed';
 end if;
 if p_booking_time is null or p_booking_time<time '12:00' or p_booking_time>time '21:00'
  or date_part('minute',p_booking_time) not in (0,30) or date_part('second',p_booking_time)<>0 then
  raise exception 'Choose a half-hour slot between 12:00 and 21:00';
 end if;
 select * into v_service from public.services s where s.id=p_service_id and s.is_active=true for share;
 if not found then raise exception 'Selected service is unavailable'; end if;
 if v_service.available_from is not null and p_booking_date<v_service.available_from then raise exception 'This service is not available yet'; end if;
 if v_service.available_until is not null and p_booking_date>v_service.available_until then raise exception 'Service availability period has ended'; end if;

 perform pg_advisory_xact_lock(hashtextextended('booking-customer:'||regexp_replace(p_mobile,'[^0-9]','','g'),0));
 perform pg_advisory_xact_lock(hashtextextended('booking-date:'||p_booking_date::text,0));

 update public.bookings b set status='expired'
 where b.booking_date=p_booking_date and b.status='pending'
   and b.hold_expires_at is not null and b.hold_expires_at<=now();

 select b.id,b.booking_access_token,b.hold_expires_at,b.booking_reference,
        b.booking_date,b.booking_time,b.service_id,b.status
 into v_existing
 from public.bookings b
 join public.customers c on c.id=b.customer_id
 where regexp_replace(c.mobile,'[^0-9]','','g')=regexp_replace(p_mobile,'[^0-9]','','g')
   and lower(btrim(c.full_name))=lower(btrim(p_full_name))
   and (
     b.status in ('payment_submitted','confirmed')
     or (b.status='pending' and b.hold_expires_at>now())
   )
 order by b.created_at desc
 limit 1
 for update of b;

 if found then
   if v_existing.booking_date=p_booking_date
      and v_existing.booking_time=p_booking_time
      and v_existing.service_id=p_service_id then
     return query select v_existing.id,v_existing.booking_access_token,NULL::timestamptz,
       'Existing booking returned; no duplicate created'::text,v_existing.booking_reference;
     return;
   end if;
   raise exception 'ACTIVE_BOOKING_EXISTS:%:%:%',
     v_existing.booking_reference,v_existing.booking_date,v_existing.booking_time;
 end if;

 select count(*) into v_count from public.bookings b where b.booking_date=p_booking_date
  and (b.status in ('payment_submitted','confirmed') or (b.status='pending' and b.hold_expires_at>now()));
 if v_count>=15 then raise exception 'Daily booking limit reached'; end if;
 if exists(select 1 from public.bookings b where b.booking_date=p_booking_date and b.booking_time=p_booking_time
  and (b.status in ('payment_submitted','confirmed') or (b.status='pending' and b.hold_expires_at>now()))) then
  raise exception 'Slot already booked';
 end if;

 insert into public.customers(full_name,mobile,email)
 values(btrim(p_full_name),btrim(p_mobile),nullif(btrim(p_email),'')) returning id into v_customer_id;
 insert into public.bookings as b(customer_id,service_id,booking_date,booking_time,status,notes,hold_expires_at)
 values(v_customer_id,p_service_id,p_booking_date,p_booking_time,'confirmed',p_notes,NULL)
 returning b.id,b.booking_access_token,b.booking_reference into v_booking_id,v_token,v_reference;
 return query select v_booking_id,v_token,NULL::timestamptz,'Booking confirmed successfully'::text,v_reference;
end;
$function$;

-- Keep the RPC return signature stable for compatibility, but do not expose payment details.
CREATE OR REPLACE FUNCTION public.admin_get_all_bookings()
 RETURNS TABLE(booking_id uuid, booking_reference text, customer_name text, mobile text, service_name text, booking_date date, booking_time time without time zone, booking_status text, payment_status text, amount numeric, utr_number text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not exists(select 1 from public.admin_users a where a.user_id=(select auth.uid()) and a.role='admin') then
  raise exception 'Admin access required';
 end if;
 return query
 select b.id,b.booking_reference,c.full_name,c.mobile,s.service_name,b.booking_date,b.booking_time,b.status,
        NULL::text,NULL::numeric,NULL::text
 from public.bookings b
 join public.customers c on c.id=b.customer_id
 left join public.services s on s.id=b.service_id
 order by b.booking_date desc,b.booking_time desc;
end;
$function$;


-- Payment RPCs are retained for history but disabled for new API calls.
REVOKE EXECUTE ON FUNCTION public.submit_booking_payment(uuid, uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.admin_get_pending_payments() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.admin_verify_booking_payment(uuid, boolean, text) FROM PUBLIC, anon, authenticated;

-- Public customer booking is intentionally available to anonymous website visitors only.
REVOKE EXECUTE ON FUNCTION public.create_booking_hold(text, text, date, time without time zone, uuid, text, text) FROM PUBLIC, authenticated;
GRANT EXECUTE ON FUNCTION public.create_booking_hold(text, text, date, time without time zone, uuid, text, text) TO anon;
