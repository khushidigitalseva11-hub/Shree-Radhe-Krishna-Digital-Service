-- Government Updates Hybrid Portal
create table if not exists public.government_updates (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 5 and 240),
  summary text not null default '' check (char_length(summary) <= 1200),
  content text not null default '',
  category text not null check (category in ('scheme','recruitment','identity','certificate','farmer','scholarship','health','pension','business','notice')),
  update_type text not null default 'information' check (update_type in ('scheme','recruitment','service','notice','information')),
  source_name text not null,
  source_url text not null,
  application_url text,
  source_published_at timestamptz,
  application_start date,
  application_end date,
  expires_at timestamptz,
  status text not null default 'pending' check (status in ('pending','approved','rejected','expired')),
  fingerprint text unique,
  verification_note text,
  collected_at timestamptz,
  verified_at timestamptz,
  verified_by uuid references auth.users(id) on delete set null,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists government_updates_public_idx on public.government_updates (status, published_at desc, application_end);
create index if not exists government_updates_category_idx on public.government_updates (category, status);
create table if not exists public.government_update_sources (
  id uuid primary key default gen_random_uuid(),
  source_name text not null check (char_length(btrim(source_name)) between 2 and 160),
  source_url text not null,
  feed_url text,
  category text not null default 'notice' check (category in ('scheme','recruitment','identity','certificate','farmer','scholarship','health','pension','business','notice')),
  is_active boolean not null default false,
  last_checked_at timestamptz,
  last_error text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(source_url)
);
alter table public.government_updates enable row level security;
alter table public.government_update_sources enable row level security;
drop policy if exists "Public can read published government updates" on public.government_updates;
create policy "Public can read published government updates" on public.government_updates for select to anon, authenticated
using (status = 'approved' and published_at is not null and (expires_at is null or expires_at > now()));
drop policy if exists "Admins manage government updates" on public.government_updates;
create policy "Admins manage government updates" on public.government_updates for all to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));
drop policy if exists "Admins manage government update sources" on public.government_update_sources;
create policy "Admins manage government update sources" on public.government_update_sources for all to authenticated
using ((select public.is_admin())) with check ((select public.is_admin()));
revoke all on public.government_updates from anon, authenticated;
revoke all on public.government_update_sources from anon, authenticated;
grant select on public.government_updates to anon, authenticated;
grant insert, update, delete on public.government_updates to authenticated;
grant select, insert, update, delete on public.government_update_sources to authenticated;
insert into public.government_update_sources (source_name, source_url, category, is_active) values
('Digital Gujarat','https://www.digitalgujarat.gov.in/','notice',false),
('OJAS Gujarat','https://ojas.gujarat.gov.in/','recruitment',false),
('GSSSB','https://gsssb.gujarat.gov.in/','recruitment',false),
('GPSC','https://gpsc.gujarat.gov.in/','recruitment',false),
('iKhedut Gujarat','https://ikhedut.gujarat.gov.in/','farmer',false),
('Tribal Development Gujarat','https://tribal.gujarat.gov.in/','scholarship',false),
('Social Justice Gujarat','https://sje.gujarat.gov.in/','scheme',false),
('myScheme','https://www.myscheme.gov.in/','scheme',false),
('National Scholarship Portal','https://scholarships.gov.in/','scholarship',false),
('PM-KISAN','https://pmkisan.gov.in/','farmer',false),
('Passport Seva','https://www.passportindia.gov.in/','identity',false),
('UIDAI','https://uidai.gov.in/','identity',false)
on conflict (source_url) do nothing;
