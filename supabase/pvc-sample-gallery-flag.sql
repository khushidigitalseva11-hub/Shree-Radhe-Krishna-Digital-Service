-- Mark selected admin-managed promotions as PVC gallery samples.
alter table public.marketing_promotions
  add column if not exists is_gallery_sample boolean not null default false;
