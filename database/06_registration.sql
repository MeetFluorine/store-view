-- ============================================================
-- Store View — self-registration with admin approval
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent). Run BEFORE merging the code.
--
-- Flow: Login page -> Register tab -> user sets own password,
-- picks role (Circle Head / AM / Admin) + circles. Profile is
-- created approval_status='pending', active=false — no panel
-- access until an existing Admin approves in Admin Panel ->
-- Users -> Pending Registration Requests.
-- Prerequisite: Authentication -> Providers -> Email ->
-- "Confirm email" OFF (already done for CH/AM ID creation).
-- ============================================================

alter table public.profiles
  add column if not exists approval_status text not null default 'approved';
alter table public.profiles
  add column if not exists requested_at timestamptz not null default now();

alter table public.profiles drop constraint if exists profiles_approval_status_check;
alter table public.profiles add constraint profiles_approval_status_check
  check (approval_status in ('pending','approved','rejected'));

-- Existing users (admin-created) stay approved/active as before.
update public.profiles set approval_status = 'approved'
where approval_status is null;

-- Self-registration: a signed-up user may insert ONLY their own
-- profile, and only as pending + inactive. They cannot approve
-- themselves or create a profile for anyone else.
drop policy if exists "profiles self register pending" on public.profiles;
create policy "profiles self register pending" on public.profiles
  for insert to authenticated
  with check (id = auth.uid()
              and approval_status = 'pending'
              and active = false);

-- Self read + admin all already exist from 04_roles_retake.sql;
-- re-assert them so this file is safe to run standalone.
alter table public.profiles enable row level security;
drop policy if exists "profiles self read"  on public.profiles;
drop policy if exists "profiles admin all"  on public.profiles;
create policy "profiles self read" on public.profiles
  for select to authenticated using (id = auth.uid());
create policy "profiles admin all" on public.profiles
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Admin emails for the "new registration" notification mail.
-- Callable by anon because registration happens before approval.
-- Returns only approved, active admins.
create or replace function public.get_admin_emails()
returns table(email text) language sql stable security definer
set search_path = public as $$
  select distinct p.email from public.profiles p
  where p.role = 'admin' and p.active
    and coalesce(p.approval_status,'approved') = 'approved';
$$;
grant execute on function public.get_admin_emails() to anon, authenticated;

-- is_admin() / can_manage_circle() must ignore pending accounts:
-- a pending Admin request must not gain admin powers before approval.
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role = 'admin' and active
                   and coalesce(approval_status,'approved') = 'approved');
$$;

create or replace function public.can_manage_circle(p_circle text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and active
                   and coalesce(approval_status,'approved') = 'approved'
                   and (role = 'admin' or p_circle = any(circles)));
$$;

-- Manager notification recipients: approved managers only.
create or replace function public.get_notify_recipients(p_circle text)
returns table(email text, role text) language sql stable security definer
set search_path = public as $$
  select distinct p.email, p.role from public.profiles p
  where p.active
    and coalesce(p.approval_status,'approved') = 'approved'
    and (p.role = 'admin' or p_circle = any(p.circles));
$$;
grant execute on function public.get_notify_recipients(text) to anon, authenticated;

-- Verify
select email, role, circles, active, approval_status
from public.profiles order by approval_status, role, email;
select * from public.get_admin_emails();
