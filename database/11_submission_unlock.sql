-- ============================================================
-- Store View — admin unlock exception for weekly submission lock
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Run AFTER 10_weekly_submission_lock.sql. Safe to re-run.
--
-- Rule (chandan, 25 Dec 2026): admin can re-open the form for
-- one store for the current week as an exception. That store
-- can then submit ONCE, even if it already submitted this
-- week, and even Wednesday-Sunday. The unlock is consumed by
-- that one submission (used = true) and cannot be reused.
-- ============================================================

create table if not exists public.submission_unlocks (
  id          uuid primary key default gen_random_uuid(),
  store_id    uuid not null references public.stores(id) on delete cascade,
  week_start  date not null,
  unlocked_by text,
  used        boolean not null default false,
  used_at     timestamptz,
  created_at  timestamptz not null default now()
);

create index if not exists submission_unlocks_store_week_idx
  on public.submission_unlocks (store_id, week_start, used);

-- RLS: only admins can create/read unlocks (same is_admin()
-- helper as 04_roles_retake.sql). The public submit form does
-- NOT read this table directly; it uses the security-definer
-- RPC below, which returns only true/false for a store code.
alter table public.submission_unlocks enable row level security;
drop policy if exists "submission_unlocks admin all" on public.submission_unlocks;
create policy "submission_unlocks admin all" on public.submission_unlocks
  for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Public check for the submit form: is this store unlocked
-- (unused unlock) for the current week? Boolean only.
create or replace function public.get_store_week_unlock(p_store_code text)
returns table(unlocked boolean)
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.submission_unlocks u
    join public.stores st on st.id = u.store_id
    where st.code = p_store_code
      and u.week_start = (date_trunc('week', now() at time zone 'Asia/Kolkata'))::date
      and not u.used
  );
$$;
grant execute on function public.get_store_week_unlock(text) to anon, authenticated;

-- Updated lock trigger: unused unlock for store + current week
-- bypasses BOTH the Mon/Tue window and the already-submitted
-- check, and is consumed by that submission.
create or replace function public.enforce_weekly_submission_lock()
returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_ist timestamp := now() at time zone 'Asia/Kolkata';
  v_dow int := extract(isodow from v_ist);  -- Mon=1 .. Sun=7
  v_unlock_id uuid;
begin
  new.week_start := (date_trunc('week', v_ist))::date;

  select u.id into v_unlock_id
  from public.submission_unlocks u
  where u.store_id = new.store_id
    and u.week_start = new.week_start
    and not u.used
  order by u.created_at
  limit 1
  for update skip locked;

  if v_unlock_id is not null then
    update public.submission_unlocks
    set used = true, used_at = now()
    where id = v_unlock_id;
    return new;
  end if;

  if v_dow not in (1, 2) then
    raise exception 'Submission opens on Monday. Weekly submission is open on Monday and Tuesday only.';
  end if;

  if exists (
    select 1 from public.submissions s
    where s.store_id = new.store_id
      and s.week_start = new.week_start
      and s.status <> 'rejected'
  ) then
    raise exception 'Already submitted this week for this store. One submission per store per week.';
  end if;

  return new;
end;
$$;

drop trigger if exists submissions_weekly_lock on public.submissions;
create trigger submissions_weekly_lock
  before insert on public.submissions
  for each row execute function public.enforce_weekly_submission_lock();

-- Verify: unlocks for the current week
select st.code, u.week_start, u.unlocked_by, u.used, u.created_at
from public.submission_unlocks u
join public.stores st on st.id = u.store_id
where u.week_start = (date_trunc('week', now() at time zone 'Asia/Kolkata'))::date
order by u.created_at desc;
