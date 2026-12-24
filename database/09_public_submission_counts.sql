-- ============================================================
-- Store View — public submitted/total KPI counts
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent).
--
-- Public gallery KPI shows only "Submitted X / Total Stores"
-- for the selected month + circle filter. This RPC returns
-- NUMBERS ONLY (month / circle / total / submitted) — no store
-- names, no submitted-by, no email, no status detail.
-- Submitted = distinct stores with an approved, pending or
-- retake-pending submission that month (same definition as the
-- admin dashboard Submitted count; rejected-only excluded).
-- ============================================================

create or replace function public.get_public_submission_counts()
returns table(month text, circle text, total_stores bigint, submitted_stores bigint)
language sql stable security definer set search_path = public as $$
  with months as (
    select distinct s.month from public.submissions s
    union
    select to_char(current_date, 'YYYY-MM')
  )
  select m.month,
         st.circle,
         count(distinct st.id) as total_stores,
         count(distinct sub.store_id) as submitted_stores
  from months m
  cross join public.stores st
  left join public.submissions sub
    on sub.store_id = st.id
   and sub.month = m.month
   and sub.status in ('approved','pending','retake_pending')
  group by m.month, st.circle
  order by m.month desc, st.circle;
$$;
grant execute on function public.get_public_submission_counts() to anon, authenticated;

-- Verify: Dec 2026 all-circle submitted should match admin Submitted
select month, sum(total_stores) as total, sum(submitted_stores) as submitted
from public.get_public_submission_counts()
group by month order by month desc;
