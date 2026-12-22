-- ============================================================
-- Store View — public photo submissions with admin approval
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent).
--
-- Flow: store user submits checklist + 16 mandatory photos
-- (no login) -> status 'pending' -> admin approves/rejects.
-- Only approved photos/checklist are visible to the public.
-- Existing admin-uploaded / imported photos stay 'approved'.
-- ============================================================

create extension if not exists pgcrypto;

-- ---------- Submissions ----------
create table if not exists public.submissions (
  id           uuid primary key default gen_random_uuid(),
  store_id     uuid not null references public.stores(id) on delete cascade,
  month        text not null check (month ~ '^\d{4}-\d{2}$'),  -- 'YYYY-MM'
  submitted_by text not null,
  mobile       text not null,
  checklist    jsonb not null default '[]'::jsonb,
  status       text not null default 'pending'
               check (status in ('pending','approved','rejected')),
  created_at   timestamptz not null default now(),
  reviewed_at  timestamptz
);

create index if not exists submissions_status_idx
  on public.submissions (status, created_at desc);
create index if not exists submissions_store_month_idx
  on public.submissions (store_id, month);

-- ---------- Photos: section + submission link + status ----------
alter table public.photos add column if not exists section text;
alter table public.photos add column if not exists submission_id uuid
  references public.submissions(id) on delete set null;
alter table public.photos add column if not exists status text
  not null default 'approved'
  check (status in ('pending','approved','rejected'));

create index if not exists photos_status_idx     on public.photos (status);
create index if not exists photos_submission_idx on public.photos (submission_id);

-- ---------- Row Level Security ----------
alter table public.submissions enable row level security;
alter table public.photos      enable row level security;

-- Submissions: public sees only approved (for store detail checklist),
-- anyone may INSERT but only as 'pending', admin does everything else.
drop policy if exists "submissions public read approved" on public.submissions;
drop policy if exists "submissions anon insert pending"  on public.submissions;
drop policy if exists "submissions admin write"          on public.submissions;

create policy "submissions public read approved" on public.submissions
  for select to anon
  using (status = 'approved');
create policy "submissions anon insert pending" on public.submissions
  for insert to anon
  with check (status = 'pending');
create policy "submissions admin write" on public.submissions
  for all to authenticated
  using (true) with check (true);

-- Photos: public sees only approved, anyone may INSERT only pending
-- submission photos, admin does everything else (approve/reject/delete).
drop policy if exists "photos public read"          on public.photos;
drop policy if exists "photos public read approved" on public.photos;
drop policy if exists "photos anon insert pending"  on public.photos;
drop policy if exists "photos admin write"          on public.photos;

create policy "photos public read approved" on public.photos
  for select to anon
  using (status = 'approved');
create policy "photos anon insert pending" on public.photos
  for insert to anon
  with check (status = 'pending' and submission_id is not null);
create policy "photos admin write" on public.photos
  for all to authenticated
  using (true) with check (true);

-- ---------- Storage ----------
-- Bucket stays public-read (existing behaviour). Anonymous uploads are
-- allowed ONLY under submissions/ (form photos, resized in browser).
-- Admin uploads/imports stay original quality under store-code paths.
insert into storage.buckets (id, name, public)
values ('store-photos', 'store-photos', true)
on conflict (id) do update set public = true;

drop policy if exists "store-photos public read"       on storage.objects;
drop policy if exists "store-photos anon submit"       on storage.objects;
drop policy if exists "store-photos admin write"       on storage.objects;

create policy "store-photos public read" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'store-photos');
create policy "store-photos anon submit" on storage.objects
  for insert to anon
  with check (bucket_id = 'store-photos' and name like 'submissions/%');
create policy "store-photos admin write" on storage.objects
  for all to authenticated
  using (bucket_id = 'store-photos')
  with check (bucket_id = 'store-photos');

-- Verify
select status, count(*) from public.submissions group by status;
select status, count(*) from public.photos group by status;
