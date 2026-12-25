-- ============================================================
-- Store View — weekly submission lock (Mon + Tue only)
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent).
--
-- Rules (chandan, 25 Dec 2026):
--   * New form submission open Monday and Tuesday only (IST).
--   * One submission per store per week (Mon-Sun week).
--   * Retake flow is an UPDATE via submit_retake RPC, not an
--     INSERT, so retakes keep working on any day, only for the
--     retake sections. This trigger never touches retakes.
--   * A rejected submission does not block resubmission that week.
-- Existing duplicate rows are left untouched (no unique index,
-- which would fail on old duplicates); the trigger blocks NEW
-- duplicates from the day this SQL runs.
-- ============================================================

-- Week column (Monday of the submission week, IST)
alter table public.submissions add column if not exists week_start date;

update public.submissions
set week_start = (date_trunc('week', created_at at time zone 'Asia/Kolkata'))::date
where week_start is null;

create index if not exists submissions_store_week_idx
  on public.submissions (store_id, week_start);

-- Enforcement trigger on INSERT (new form submissions only)
create or replace function public.enforce_weekly_submission_lock()
returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_ist timestamp := now() at time zone 'Asia/Kolkata';
  v_dow int := extract(isodow from v_ist);  -- Mon=1 .. Sun=7
begin
  new.week_start := (date_trunc('week', v_ist))::date;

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

-- Public lock check for the submit form: date only, no personal
-- data (no name/email/status detail beyond submitted-or-not).
create or replace function public.get_store_week_submission(p_store_code text)
returns table(submitted_on date)
language sql stable security definer set search_path = public as $$
  select (s.created_at at time zone 'Asia/Kolkata')::date
  from public.submissions s
  join public.stores st on st.id = s.store_id
  where st.code = p_store_code
    and s.week_start = (date_trunc('week', now() at time zone 'Asia/Kolkata'))::date
    and s.status <> 'rejected'
  order by s.created_at
  limit 1;
$$;
grant execute on function public.get_store_week_submission(text) to anon, authenticated;

-- Verify: this week's submissions per store
select st.code, s.week_start, s.status,
       (s.created_at at time zone 'Asia/Kolkata')::date as submitted_on
from public.submissions s
join public.stores st on st.id = s.store_id
where s.week_start = (date_trunc('week', now() at time zone 'Asia/Kolkata'))::date
order by st.code, s.created_at;
