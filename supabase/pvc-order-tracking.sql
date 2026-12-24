-- PVC order tracking schema and RPCs.
-- Applied to Supabase project ajdomjtvrwtunuzvetir.

create table if not exists public.pvc_orders (
  id uuid primary key default gen_random_uuid(),
  order_reference text not null unique,
  customer_id uuid not null references public.customers(id) on delete restrict,
  card_type text not null check (char_length(btrim(card_type)) between 2 and 100),
  copy_type text not null check (copy_type in ('pdf','hard_copy')),
  quantity integer not null check (quantity between 1 and 50),
  delivery_mode text not null check (delivery_mode in ('pickup','courier')),
  delivery_address text,
  city text,
  pincode text,
  notes text,
  status text not null default 'pending' check (status in ('pending','confirmed','printing','ready','shipped','delivered','cancelled')),
  courier_name text,
  tracking_number text,
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint pvc_orders_courier_address_check check (
    delivery_mode <> 'courier' or (
      nullif(btrim(delivery_address),'') is not null
      and nullif(btrim(city),'') is not null
      and pincode ~ '^[0-9]{6}$'
    )
  ),
  constraint pvc_orders_tracking_check check (
    status <> 'shipped' or nullif(btrim(tracking_number),'') is not null
  )
);
create index if not exists pvc_orders_created_at_idx on public.pvc_orders(created_at desc);
create index if not exists pvc_orders_status_idx on public.pvc_orders(status);
create index if not exists pvc_orders_customer_idx on public.pvc_orders(customer_id);
alter table public.pvc_orders enable row level security;
revoke all on public.pvc_orders from anon, authenticated;
grant select, update on public.pvc_orders to authenticated;
drop policy if exists "Admins view PVC orders" on public.pvc_orders;
create policy "Admins view PVC orders" on public.pvc_orders for select to authenticated using ((select public.is_admin()));
drop policy if exists "Admins update PVC orders" on public.pvc_orders;
create policy "Admins update PVC orders" on public.pvc_orders for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

create or replace function public.create_pvc_order(
 p_full_name text,p_mobile text,p_card_type text,p_copy_type text,p_quantity integer,p_delivery_mode text,
 p_delivery_address text default null,p_city text default null,p_pincode text default null,p_notes text default null
) returns table(order_id uuid,order_reference text)
language plpgsql security definer set search_path=''
as $function$
declare v_customer_id uuid;v_order_id uuid;v_reference text;v_mobile text;
begin
 if nullif(btrim(p_full_name),'') is null or char_length(btrim(p_full_name))<2 then raise exception 'Valid customer name is required'; end if;
 v_mobile:=regexp_replace(coalesce(p_mobile,''),'[^0-9]','','g');
 if v_mobile !~ '^[0-9]{10}$' then raise exception 'Valid 10 digit mobile number is required'; end if;
 if nullif(btrim(p_card_type),'') is null or char_length(btrim(p_card_type))>100 then raise exception 'Select a valid PVC card type'; end if;
 if p_copy_type not in ('pdf','hard_copy') then raise exception 'Select PDF or hard copy'; end if;
 if p_quantity is null or p_quantity<1 or p_quantity>50 then raise exception 'Quantity must be between 1 and 50'; end if;
 if p_delivery_mode not in ('pickup','courier') then raise exception 'Select pickup or courier delivery'; end if;
 if p_delivery_mode='courier' and (
   nullif(btrim(p_delivery_address),'') is null or nullif(btrim(p_city),'') is null or coalesce(p_pincode,'') !~ '^[0-9]{6}$'
 ) then raise exception 'Complete courier address, city and 6 digit pincode'; end if;
 perform pg_advisory_xact_lock(hashtextextended('pvc-customer:'||v_mobile,0));
 select c.id into v_customer_id from public.customers c
 where regexp_replace(coalesce(c.mobile,''),'[^0-9]','','g')=v_mobile order by c.created_at desc limit 1;
 if v_customer_id is null then
  insert into public.customers(full_name,mobile) values(btrim(p_full_name),v_mobile) returning id into v_customer_id;
 else update public.customers set full_name=btrim(p_full_name) where id=v_customer_id; end if;
 v_reference:='PVC-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8));
 insert into public.pvc_orders(order_reference,customer_id,card_type,copy_type,quantity,delivery_mode,delivery_address,city,pincode,notes)
 values(v_reference,v_customer_id,btrim(p_card_type),p_copy_type,p_quantity,p_delivery_mode,
 nullif(btrim(p_delivery_address),''),nullif(btrim(p_city),''),nullif(btrim(p_pincode),''),nullif(btrim(p_notes),'')) returning id into v_order_id;
 return query select v_order_id,v_reference;
end;$function$;

create or replace function public.admin_get_pvc_orders()
returns table(order_id uuid,order_reference text,customer_name text,mobile text,card_type text,copy_type text,quantity integer,delivery_mode text,delivery_address text,city text,pincode text,notes text,order_status text,courier_name text,tracking_number text,admin_note text,created_at timestamptz,updated_at timestamptz)
language plpgsql security definer set search_path=''
as $function$
begin
 if not coalesce((select public.is_admin()),false) then raise exception 'Admin access required'; end if;
 return query select o.id,o.order_reference,c.full_name,c.mobile,o.card_type,o.copy_type,o.quantity,o.delivery_mode,o.delivery_address,o.city,o.pincode,o.notes,o.status,o.courier_name,o.tracking_number,o.admin_note,o.created_at,o.updated_at
 from public.pvc_orders o join public.customers c on c.id=o.customer_id order by o.created_at desc;
end;$function$;

create or replace function public.admin_update_pvc_order(p_order_id uuid,p_status text,p_courier_name text default null,p_tracking_number text default null,p_admin_note text default null)
returns text language plpgsql security definer set search_path=''
as $function$
begin
 if not coalesce((select public.is_admin()),false) then raise exception 'Admin access required'; end if;
 if p_status not in ('pending','confirmed','printing','ready','shipped','delivered','cancelled') then raise exception 'Invalid PVC order status'; end if;
 if p_status='shipped' and nullif(btrim(p_tracking_number),'') is null then raise exception 'Courier tracking number is required before marking shipped'; end if;
 update public.pvc_orders set status=p_status,courier_name=nullif(btrim(p_courier_name),''),tracking_number=nullif(btrim(p_tracking_number),''),admin_note=nullif(btrim(p_admin_note),''),updated_at=now() where id=p_order_id;
 if not found then raise exception 'PVC order not found'; end if;
 return 'updated';
end;$function$;

revoke all on function public.create_pvc_order(text,text,text,text,integer,text,text,text,text,text) from public;
grant execute on function public.create_pvc_order(text,text,text,text,integer,text,text,text,text,text) to anon,authenticated;
revoke all on function public.admin_get_pvc_orders() from public,anon;
grant execute on function public.admin_get_pvc_orders() to authenticated;
revoke all on function public.admin_update_pvc_order(uuid,text,text,text,text) from public,anon;
grant execute on function public.admin_update_pvc_order(uuid,text,text,text,text) to authenticated;
