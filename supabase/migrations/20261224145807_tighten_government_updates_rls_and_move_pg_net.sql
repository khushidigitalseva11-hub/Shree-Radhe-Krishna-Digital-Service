-- Move pg_net out of public and consolidate public/admin SELECT visibility into one policy.
create schema if not exists extensions;
drop extension if exists pg_net;
create extension pg_net with schema extensions;

drop policy if exists "Admins manage government updates" on public.government_updates;
drop policy if exists "Public can read published government updates" on public.government_updates;
create policy "Public and admins can read government updates"
on public.government_updates for select to anon, authenticated
using (
  (
    status = 'approved'
    and published_at is not null
    and (expires_at is null or expires_at > now())
    and (application_end is null or application_end >= (now() at time zone 'Asia/Kolkata')::date)
  )
  or (select public.is_admin())
);
create policy "Admins insert government updates"
on public.government_updates for insert to authenticated
with check ((select public.is_admin()));
create policy "Admins update government updates"
on public.government_updates for update to authenticated
using ((select public.is_admin()))
with check ((select public.is_admin()));
create policy "Admins delete government updates"
on public.government_updates for delete to authenticated
using ((select public.is_admin()));
