-- ============================================================
-- Store View (Dedicated Store Arrangement) — full-stack schema
-- Run this ONCE in the NEW Supabase project:
--   Supabase Dashboard -> SQL Editor -> New query -> paste -> Run
-- Safe to re-run (idempotent).
-- ============================================================

create extension if not exists pgcrypto;

-- ---------- Tables ----------
create table if not exists public.stores (
  id         uuid primary key default gen_random_uuid(),
  code       text not null unique,
  name       text not null,
  circle     text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.photos (
  id           uuid primary key default gen_random_uuid(),
  store_id     uuid not null references public.stores(id) on delete cascade,
  month        text not null check (month ~ '^\d{4}-\d{2}$'),  -- 'YYYY-MM'
  storage_path text not null unique,
  caption      text,
  uploaded_by  text,
  created_at   timestamptz not null default now()
);

create index if not exists photos_store_month_idx on public.photos (store_id, month);
create index if not exists photos_month_idx       on public.photos (month);

-- ---------- Row Level Security ----------
-- Public (anyone with the link) can VIEW. Only a logged-in admin can
-- add / change / delete. Create the admin user in:
--   Supabase Dashboard -> Authentication -> Users -> Add user
alter table public.stores enable row level security;
alter table public.photos enable row level security;

drop policy if exists "stores public read"   on public.stores;
drop policy if exists "stores admin write"   on public.stores;
drop policy if exists "photos public read"   on public.photos;
drop policy if exists "photos admin write"   on public.photos;

create policy "stores public read" on public.stores
  for select to anon, authenticated using (true);
create policy "stores admin write" on public.stores
  for all to authenticated using (true) with check (true);

create policy "photos public read" on public.photos
  for select to anon, authenticated using (true);
create policy "photos admin write" on public.photos
  for all to authenticated using (true) with check (true);

-- ---------- Storage bucket ----------
insert into storage.buckets (id, name, public)
values ('store-photos', 'store-photos', true)
on conflict (id) do update set public = true;

drop policy if exists "store-photos public read"  on storage.objects;
drop policy if exists "store-photos admin write"  on storage.objects;

create policy "store-photos public read" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'store-photos');

create policy "store-photos admin write" on storage.objects
  for all to authenticated
  using (bucket_id = 'store-photos')
  with check (bucket_id = 'store-photos');

-- ---------- Seed: existing 9 stores ----------
insert into public.stores (code, name, circle) values
  ('IXR_DS_Ranchi',        'Ranchi',        'JHR'),
  ('BTE_DS_Bharatpur',     'Bharatpur',     'RAJ'),
  ('Jai_DS_KarniVihar',    'Karni Vihar',   'RAJ'),
  ('Jai_DS_Muralipura',    'Muralipura',    'RAJ'),
  ('Jai_DS_ShastriNagar',  'Shastri Nagar', 'RAJ'),
  ('JDP_DS_MahaveerNagar', 'Jodhpur',       'RAJ'),
  ('KOT_DS_Kota',          'Kota',          'RAJ'),
  ('PTRD_DS_Bhiwadi',      'Bhiwadi',       'RAJ'),
  ('JHS_DS_Jhansi',        'Jhansi',        'UPE')
on conflict (code) do update
  set name = excluded.name, circle = excluded.circle;

-- Verify
select code, name, circle from public.stores order by circle, name;
