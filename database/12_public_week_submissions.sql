-- ============================================================
-- Store View — public week-wise submitted stores
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Run AFTER 10_weekly_submission_lock.sql. Safe to re-run.
--
-- Public gallery week filter must filter by WEEK, not month
-- (25 Dec 2026: Week 53 selected showed Week 52 data because
-- photos/KPI were month-keyed). This RPC returns ONLY store
-- code + week_start for approved/pending/retake-pending
-- submissions — no names, emails, remarks or status detail.
-- ============================================================

create or replace function public.get_public_week_submissions()
returns table(store_code text, week_start date)
language sql stable security definer set search_path = public as $$
  select distinct st.code,
    coalesce(s.week_start,
      (date_trunc('week', s.created_at at time zone 'Asia/Kolkata'))::date)
  from public.submissions s
  join public.stores st on st.id = s.store_id
  where s.status in ('approved','pending','retake_pending');
$$;
grant execute on function public.get_public_week_submissions() to anon, authenticated;

-- Verify: submitted stores per week (current week vs next week)
select week_start, count(*) as submitted_stores
from public.get_public_week_submissions()
group by week_start order by week_start desc;
