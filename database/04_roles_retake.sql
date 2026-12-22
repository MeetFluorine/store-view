-- ============================================================
-- Store View — roles (Admin / Circle Head / AM), per-photo
-- approve/retake, official-email submissions.
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent). Run BEFORE merging the code.
--
-- IMPORTANT (one-time, for instant CH/AM ID creation):
--   Authentication -> Providers -> Email -> turn OFF
--   "Confirm email". Warna nayi ID login nahi kar payegi.
-- ============================================================

create extension if not exists pgcrypto;

-- ---------- Profiles / roles ----------
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  name       text not null default '',
  email      text not null,
  role       text not null default 'circle_head'
             check (role in ('admin','circle_head','am')),
  circles    text[] not null default '{}',
  active     boolean not null default true,
  created_at timestamptz not null default now()
);

-- Seed existing admin (office email) as Admin.
insert into public.profiles (id, name, email, role, circles, active)
select id, 'Chandan', email, 'admin', '{}', true
from auth.users where email = 'chandan.yadav@shadowfax.in'
on conflict (id) do update set role = 'admin', active = true;

-- ---------- Submission / photo columns ----------
alter table public.submissions add column if not exists submitter_email text;
alter table public.submissions add column if not exists retake_token uuid;
alter table public.submissions alter column mobile drop not null;
create unique index if not exists submissions_retake_token_idx
  on public.submissions (retake_token) where retake_token is not null;

alter table public.submissions drop constraint if exists submissions_status_check;
alter table public.submissions add constraint submissions_status_check
  check (status in ('pending','approved','rejected','retake_pending'));

alter table public.photos add column if not exists review_remark text;
alter table public.photos add column if not exists reviewed_by text;
alter table public.photos add column if not exists reviewed_at timestamptz;
alter table public.photos drop constraint if exists photos_status_check;
alter table public.photos add constraint photos_status_check
  check (status in ('pending','approved','rejected','retake'));

-- ---------- Helper functions (security definer, no RLS recursion) ----------
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'admin' and active);
$$;

create or replace function public.can_manage_circle(p_circle text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and active
                   and (role = 'admin' or p_circle = any(circles)));
$$;

-- Manager emails for notification on public submit (admins + circle CH/AM).
create or replace function public.get_notify_recipients(p_circle text)
returns table(email text, role text) language sql stable security definer set search_path = public as $$
  select distinct p.email, p.role from public.profiles p
  where p.active and (p.role = 'admin' or p_circle = any(p.circles));
$$;
grant execute on function public.get_notify_recipients(text) to anon, authenticated;

-- ---------- RLS: profiles ----------
alter table public.profiles enable row level security;
drop policy if exists "profiles self read"  on public.profiles;
drop policy if exists "profiles admin all"  on public.profiles;
create policy "profiles self read" on public.profiles
  for select to authenticated using (id = auth.uid());
create policy "profiles admin all" on public.profiles
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ---------- RLS: stores (public read, admin write) ----------
drop policy if exists "stores admin write" on public.stores;
create policy "stores admin write" on public.stores
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- ---------- RLS: submissions (scoped managers) ----------
drop policy if exists "submissions admin write" on public.submissions;
drop policy if exists "submissions manager read"   on public.submissions;
drop policy if exists "submissions manager update" on public.submissions;
drop policy if exists "submissions admin delete"   on public.submissions;
create policy "submissions manager read" on public.submissions
  for select to authenticated
  using (exists (select 1 from public.stores st
                 where st.id = store_id and public.can_manage_circle(st.circle)));
create policy "submissions manager update" on public.submissions
  for update to authenticated
  using (exists (select 1 from public.stores st
                 where st.id = store_id and public.can_manage_circle(st.circle)))
  with check (exists (select 1 from public.stores st
                 where st.id = store_id and public.can_manage_circle(st.circle)));
create policy "submissions admin delete" on public.submissions
  for delete to authenticated using (public.is_admin());

-- ---------- RLS: photos (scoped managers) ----------
drop policy if exists "photos admin write"      on public.photos;
drop policy if exists "photos manager read"     on public.photos;
drop policy if exists "photos manager update"   on public.photos;
drop policy if exists "photos admin insert"     on public.photos;
drop policy if exists "photos admin delete"     on public.photos;
create policy "photos manager read" on public.photos
  for select to authenticated
  using (exists (select 1 from public.stores st
                 where st.id = store_id and public.can_manage_circle(st.circle)));
create policy "photos manager update" on public.photos
  for update to authenticated
  using (exists (select 1 from public.stores st
                 where st.id = store_id and public.can_manage_circle(st.circle)))
  with check (exists (select 1 from public.stores st
                 where st.id = store_id and public.can_manage_circle(st.circle)));
create policy "photos admin insert" on public.photos
  for insert to authenticated with check (public.is_admin());
create policy "photos admin delete" on public.photos
  for delete to authenticated using (public.is_admin());

-- ---------- Storage: admin write; anon only submissions/ ----------
drop policy if exists "store-photos admin write" on storage.objects;
create policy "store-photos admin write" on storage.objects
  for all to authenticated
  using (bucket_id = 'store-photos' and public.is_admin())
  with check (bucket_id = 'store-photos' and public.is_admin());

-- ---------- Retake RPCs (token-gated, anon) ----------
create or replace function public.get_retake_submission(p_token uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when s.id is null then null else jsonb_build_object(
    'submission_id', s.id, 'month', s.month,
    'submitted_by', s.submitted_by, 'submitter_email', s.submitter_email,
    'store_code', st.code, 'store_name', st.name, 'circle', st.circle,
    'retake_photos', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', ph.id, 'section', ph.section, 'review_remark', ph.review_remark)
        order by ph.section)
      from public.photos ph
      where ph.submission_id = s.id and ph.status = 'retake'), '[]'::jsonb),
    'approved_sections', coalesce((
      select jsonb_agg(ph.section order by ph.section)
      from public.photos ph
      where ph.submission_id = s.id and ph.status = 'approved'), '[]'::jsonb),
    'flagged_checklist', coalesce((
      select jsonb_agg(c) from jsonb_array_elements(s.checklist) c
      where (c->>'correction')::boolean is true), '[]'::jsonb)
  ) end
  from (select 1) x
  left join public.submissions s
    on s.retake_token = p_token and s.status = 'retake_pending'
  left join public.stores st on st.id = s.store_id;
$$;
grant execute on function public.get_retake_submission(uuid) to anon, authenticated;

create or replace function public.submit_retake(
  p_token uuid, p_photos jsonb, p_checklist jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_sub public.submissions%rowtype;
  v_circle text;
  item jsonb;
begin
  select s.* into v_sub from public.submissions s
  where s.retake_token = p_token and s.status = 'retake_pending';
  if v_sub.id is null then
    raise exception 'Invalid or expired retake link';
  end if;

  -- Replace only this submission's retake photos with new uploads.
  for item in select * from jsonb_array_elements(coalesce(p_photos,'[]'::jsonb))
  loop
    update public.photos
       set storage_path = item->>'storage_path',
           status = 'pending', review_remark = null
     where id = (item->>'photo_id')::uuid
       and submission_id = v_sub.id and status = 'retake';
  end loop;

  -- Merge corrected checklist items, clear their correction flags.
  if p_checklist is not null and jsonb_array_length(p_checklist) > 0 then
    update public.submissions s set checklist = (
      select jsonb_agg(
        case when u.item is not null then
          c || jsonb_build_object(
            'available', u.available, 'qty', u.qty,
            'correction', false, 'correction_remark', '')
        else c end)
      from jsonb_array_elements(s.checklist) c
      left join jsonb_to_recordset(p_checklist)
        as u(item text, available boolean, qty numeric)
        on u.item = c->>'item')
    where s.id = v_sub.id;
  end if;

  -- Back to pending review; token rotates away (link single-use).
  update public.submissions
     set status = 'pending', retake_token = null
   where id = v_sub.id;

  select circle into v_circle from public.stores where id = v_sub.store_id;
  return jsonb_build_object('ok', true, 'circle', v_circle,
                            'submission_id', v_sub.id);
end;
$$;
grant execute on function public.submit_retake(uuid, jsonb, jsonb) to anon, authenticated;

-- Verify
select email, role, circles, active from public.profiles order by role, email;
select status, count(*) from public.submissions group by status;
select status, count(*) from public.photos group by status;

-- Fix 22 Dec 2026: logged-in (authenticated) users also submit the form
-- (e.g. admin testing) — anon-only insert caused RLS error for them.
drop policy if exists "submissions auth insert pending" on public.submissions;
create policy "submissions auth insert pending" on public.submissions
  for insert to authenticated
  with check (status = 'pending');
drop policy if exists "photos auth insert pending" on public.photos;
create policy "photos auth insert pending" on public.photos
  for insert to authenticated
  with check (status = 'pending' and submission_id is not null);

-- Second default admin (22 Dec 2026): Saurav Verma runs the process with Chandan.
insert into public.profiles (id, name, email, role, circles, active)
select id, 'Saurav Verma', email, 'admin', '{}', true
from auth.users where email = 'saurav.verma@shadowfax.in'
on conflict (id) do update set role = 'admin', active = true;
