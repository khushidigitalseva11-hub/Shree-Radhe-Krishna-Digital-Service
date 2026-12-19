-- Admin booking completion status + date-controlled marketing promotions.
-- Public visitors can only read active promotions inside their date window.
-- Only authenticated Admin users may manage promotions and upload public marketing media.

create table if not exists public.marketing_promotions (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  service_id uuid references public.services(id) on delete set null,
  media_path text not null,
  media_type text not null check (media_type in ('image','video')),
  button_label text not null default 'એપોઇન્ટમેન્ટ',
  start_date date not null default (now() at time zone 'Asia/Kolkata')::date,
  end_date date not null,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint marketing_promotions_valid_date_range check (end_date >= start_date)
);

create index if not exists marketing_promotions_public_schedule_idx
  on public.marketing_promotions (is_active, start_date, end_date, sort_order);

alter table public.marketing_promotions enable row level security;
grant select on public.marketing_promotions to anon, authenticated;
grant insert, update, delete on public.marketing_promotions to authenticated;

create policy "Public can view active dated promotions"
  on public.marketing_promotions
  for select
  to anon, authenticated
  using (
    is_active = true
    and (now() at time zone 'Asia/Kolkata')::date >= start_date
    and (now() at time zone 'Asia/Kolkata')::date <= end_date
  );

create policy "Admins manage website promotions"
  on public.marketing_promotions
  for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'site-promotions',
  'site-promotions',
  true,
  52428800,
  array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm','video/quicktime']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create policy "Admins read website promotion files"
  on storage.objects
  for select
  to authenticated
  using (bucket_id = 'site-promotions' and public.is_admin());

create policy "Admins upload website promotion files"
  on storage.objects
  for insert
  to authenticated
  with check (bucket_id = 'site-promotions' and public.is_admin());

create policy "Admins update website promotion files"
  on storage.objects
  for update
  to authenticated
  using (bucket_id = 'site-promotions' and public.is_admin())
  with check (bucket_id = 'site-promotions' and public.is_admin());

create policy "Admins delete website promotion files"
  on storage.objects
  for delete
  to authenticated
  using (bucket_id = 'site-promotions' and public.is_admin());

create or replace function public.admin_mark_booking_completed(p_booking_id uuid)
returns text
language plpgsql
security invoker
set search_path to ''
as $function$
begin
  if not exists (
    select 1
    from public.admin_users a
    where a.user_id = (select auth.uid())
      and a.role = 'admin'
  ) then
    raise exception 'Admin access required';
  end if;

  update public.bookings b
  set status = 'completed'
  where b.id = p_booking_id
    and b.status in ('confirmed','payment_submitted');

  if found then
    return 'completed';
  end if;

  if exists (
    select 1 from public.bookings b
    where b.id = p_booking_id and b.status = 'completed'
  ) then
    return 'already_completed';
  end if;

  raise exception 'Only confirmed bookings can be marked completed';
end;
$function$;

revoke all on function public.admin_mark_booking_completed(uuid) from public, anon, authenticated;
-- Row-level security policy 'Admin manages bookings' still restricts these privileges to admins.
grant select, update on public.bookings to authenticated;
grant execute on function public.admin_mark_booking_completed(uuid) to authenticated;
