-- Customer document upload system for Shri Radhe Krishna Digital Service
-- Apply to the existing Supabase project. Customer files remain private.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('booking-customer-documents','booking-customer-documents',false,10485760,
  array['application/pdf','image/jpeg','image/png','image/webp','image/heic'])
on conflict (id) do update set public=false,file_size_limit=10485760,allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "Customers upload documents with booking token" on storage.objects;
create policy "Customers upload documents with booking token"
on storage.objects for insert to anon, authenticated
with check (
  bucket_id='booking-customer-documents'
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and (storage.foldername(name))[2] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.bookings b
    where b.id::text=(storage.foldername(name))[1]
      and b.booking_access_token::text=(storage.foldername(name))[2]
      and b.status in ('pending','payment_submitted','confirmed','completed')
  )
  and lower(storage.extension(name)) in ('pdf','jpg','jpeg','png','webp','heic')
);

drop policy if exists "Admins read customer booking documents" on storage.objects;
create policy "Admins read customer booking documents"
on storage.objects for select to authenticated
using (
  bucket_id='booking-customer-documents'
  and exists(select 1 from public.admin_users a where a.user_id=(select auth.uid()) and a.role='admin')
);

create or replace function public.admin_get_booking_documents()
returns table (
  booking_id uuid, booking_reference text, customer_name text, mobile text,
  file_path text, file_name text, content_type text, file_size bigint, uploaded_at timestamptz
)
language plpgsql security definer set search_path=''
as $$
begin
  if not exists(select 1 from public.admin_users a where a.user_id=(select auth.uid()) and a.role='admin') then
    raise exception 'Admin access required';
  end if;
  return query
  select b.id,b.booking_reference,c.full_name,c.mobile,o.name,split_part(o.name,'/',3),
         coalesce(o.metadata->>'mimetype','application/octet-stream'),
         nullif(o.metadata->>'size','')::bigint,o.created_at
  from storage.objects o
  join public.bookings b on b.id::text=(storage.foldername(o.name))[1]
  join public.customers c on c.id=b.customer_id
  where o.bucket_id='booking-customer-documents'
  order by o.created_at desc;
end;
$$;
revoke all on function public.admin_get_booking_documents() from public,anon;
grant execute on function public.admin_get_booking_documents() to authenticated;
