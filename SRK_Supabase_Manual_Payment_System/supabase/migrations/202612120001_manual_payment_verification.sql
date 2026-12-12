-- Shri Radhe Krishna Digital Service
-- Manual UPI payment verification schema
create extension if not exists pgcrypto;

do $$ begin
  create type public.app_role as enum ('customer', 'admin');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.order_status as enum ('pending_payment', 'under_verification', 'confirmed', 'rejected', 'cancelled');
exception when duplicate_object then null; end $$;

do $$ begin
  create type public.payment_status as enum ('submitted', 'verified', 'rejected');
exception when duplicate_object then null; end $$;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role public.app_role not null default 'customer',
  display_name text,
  created_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, role, display_name)
  values (new.id, 'customer', coalesce(new.raw_user_meta_data->>'full_name', new.email))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'admin'
  );
$$;

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique,
  customer_name text not null,
  customer_phone text not null,
  service_code text not null,
  service_name text not null,
  booking_date date,
  booking_time text,
  amount_due numeric(10,2) not null check (amount_due > 0),
  currency text not null default 'INR' check (currency = 'INR'),
  status public.order_status not null default 'pending_payment',
  customer_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  amount_claimed numeric(10,2) not null check (amount_claimed > 0),
  utr text not null,
  utr_normalized text generated always as (lower(regexp_replace(trim(utr), '\s+', '', 'g'))) stored,
  status public.payment_status not null default 'submitted',
  submitted_at timestamptz not null default now(),
  verified_by uuid references auth.users(id),
  verified_at timestamptz,
  bank_credit_reference text,
  admin_note text,
  constraint payments_utr_not_empty check (length(trim(utr)) >= 6)
);

create unique index if not exists payments_unique_utr
on public.payments (utr_normalized);

create index if not exists payments_order_id_idx on public.payments(order_id);
create index if not exists payments_status_idx on public.payments(status, submitted_at desc);
create index if not exists orders_status_idx on public.orders(status, created_at desc);

create table if not exists public.payment_proofs (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments(id) on delete cascade,
  storage_path text not null unique,
  original_file_name text not null,
  mime_type text not null check (mime_type in ('image/jpeg','image/png','application/pdf')),
  file_size_bytes bigint not null check (file_size_bytes > 0 and file_size_bytes <= 5242880),
  created_at timestamptz not null default now()
);

create table if not exists public.payment_qr_settings (
  id integer primary key default 1 check (id = 1),
  payee_name text not null,
  upi_id text not null,
  qr_image_path text not null,
  is_active boolean not null default true,
  updated_at timestamptz not null default now()
);

insert into public.payment_qr_settings (id, payee_name, upi_id, qr_image_path)
values (1, 'Mr. Vasava Kaushik Kumar', '7202982766-2@okbizaxis', 'payment-qr.png')
on conflict (id) do nothing;

create table if not exists public.payment_audit_logs (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid references public.payments(id) on delete set null,
  order_id uuid references public.orders(id) on delete set null,
  actor_id uuid references auth.users(id),
  action text not null check (action in ('payment_submitted','payment_verified','payment_rejected','qr_updated')),
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.orders enable row level security;
alter table public.payments enable row level security;
alter table public.payment_proofs enable row level security;
alter table public.payment_qr_settings enable row level security;
alter table public.payment_audit_logs enable row level security;

drop policy if exists "profile owner or admin read" on public.profiles;
create policy "profile owner or admin read" on public.profiles
for select to authenticated using (id = (select auth.uid()) or public.is_admin());

drop policy if exists "public can read active payment qr settings" on public.payment_qr_settings;
create policy "public can read active payment qr settings" on public.payment_qr_settings
for select to anon, authenticated using (is_active = true);

drop policy if exists "admin can manage qr settings" on public.payment_qr_settings;
create policy "admin can manage qr settings" on public.payment_qr_settings
for all to authenticated using (public.is_admin()) with check (public.is_admin());

drop policy if exists "admin can read orders" on public.orders;
create policy "admin can read orders" on public.orders
for select to authenticated using (public.is_admin());

drop policy if exists "admin can read payments" on public.payments;
create policy "admin can read payments" on public.payments
for select to authenticated using (public.is_admin());

drop policy if exists "admin can read proofs" on public.payment_proofs;
create policy "admin can read proofs" on public.payment_proofs
for select to authenticated using (public.is_admin());

drop policy if exists "admin can read audit logs" on public.payment_audit_logs;
create policy "admin can read audit logs" on public.payment_audit_logs
for select to authenticated using (public.is_admin());

-- No browser/anon INSERT or UPDATE policies are intentionally provided for orders/payments.
-- Public writes are performed by Edge Functions using server-side validation.
-- Private proof bucket: only server-side Edge Functions may upload; admins view via signed URLs.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('payment-proofs', 'payment-proofs', false, 5242880, array['image/jpeg','image/png','application/pdf'])
on conflict (id) do update set public = false, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','application/pdf'];

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('payment-qr', 'payment-qr', true, 2097152, array['image/png','image/jpeg','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 2097152,
  allowed_mime_types = array['image/png','image/jpeg','image/webp'];

-- QR bucket writes are admin-only. Public read is allowed for the customer checkout page.
drop policy if exists "public can read payment qr" on storage.objects;
create policy "public can read payment qr" on storage.objects
for select to anon, authenticated using (bucket_id = 'payment-qr');

drop policy if exists "admins manage payment qr" on storage.objects;
create policy "admins manage payment qr" on storage.objects
for all to authenticated using (bucket_id = 'payment-qr' and public.is_admin())
with check (bucket_id = 'payment-qr' and public.is_admin());

grant usage on schema public to anon, authenticated;
grant select on public.payment_qr_settings to anon, authenticated;
grant select on public.profiles, public.orders, public.payments, public.payment_proofs, public.payment_audit_logs to authenticated;
