alter table public.services add column if not exists logo_path text;
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('service-logos','service-logos',true,5242880,array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do update set public=excluded.public,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
create policy "Admins upload service logos" on storage.objects for insert to authenticated with check (bucket_id='service-logos' and public.is_admin());
create policy "Admins update service logos" on storage.objects for update to authenticated using (bucket_id='service-logos' and public.is_admin()) with check (bucket_id='service-logos' and public.is_admin());
create policy "Admins delete service logos" on storage.objects for delete to authenticated using (bucket_id='service-logos' and public.is_admin());