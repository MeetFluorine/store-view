-- ============================================================
-- Store View — weekly lock hardening (28 Dec 2026)
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Run AFTER 10/11/12. Safe to re-run, EXCEPT the unique index
-- step will fail if same-store same-week duplicate rows already
-- exist (see the report query at the end — clean those first,
-- do not delete without chandan's word).
--
-- Change vs SQL 11: an admin unlock now bypasses ONLY the
-- Monday-Tuesday window. It can no longer create a second
-- submission for a store that already submitted this week
-- (pending, retake-pending or approved). Retake flow is an
-- UPDATE via submit_retake RPC and is untouched.
-- ============================================================

create or replace function public.enforce_weekly_submission_lock()
returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_ist timestamp := now() at time zone 'Asia/Kolkata';
  v_dow int := extract(isodow from v_ist);  -- Mon=1 .. Sun=7
  v_unlock_id uuid;
begin
  new.week_start := (date_trunc('week', v_ist))::date;

  -- One submission per store per week — no exceptions, unlock
  -- included. A rejected submission does not block resubmission.
  if exists (
    select 1 from public.submissions s
    where s.store_id = new.store_id
      and s.week_start = new.week_start
      and s.status <> 'rejected'
  ) then
    raise exception 'Already submitted this week for this store. One submission per store per week.';
  end if;

  if v_dow in (1, 2) then
    return new;
  end if;

  -- Outside Mon-Tue: only an unused admin unlock lets it through.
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

  raise exception 'Submission opens on Monday. Weekly submission is open on Monday and Tuesday only.';
end;
$$;

drop trigger if exists submissions_weekly_lock on public.submissions;
create trigger submissions_weekly_lock
  before insert on public.submissions
  for each row execute function public.enforce_weekly_submission_lock();

-- Hard guarantee against concurrent double-submits (two inserts
-- racing past the trigger check). Fails if duplicates already
-- exist — run the report query below first if it errors.
create unique index if not exists submissions_one_per_store_week_uidx
  on public.submissions (store_id, week_start)
  where status <> 'rejected';

-- Report: existing same-store same-week duplicates (should be 0 rows)
select st.code, s.week_start, count(*) as rows_in_week,
       string_agg(s.status, ', ' order by s.created_at) as statuses
from public.submissions s
join public.stores st on st.id = s.store_id
where s.status <> 'rejected'
group by st.code, s.week_start
having count(*) > 1
order by s.week_start desc, st.code;
