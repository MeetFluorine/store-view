-- ============================================================
-- Store View — blank placeholder cards for retake-pending sections
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent).
--
-- Public gallery shows approved photos live; sections still in
-- retake / re-review on a PARTIALLY approved submission show a
-- blank "Photo pending — retake requested" card. This RPC returns
-- ONLY store_code/month/section/status — no photo path, no remark —
-- so the old wrong photo is never exposed publicly.
-- First-time pending submissions (nothing approved yet) return
-- nothing: client does not see unapproved stores.
-- ============================================================

create or replace function public.get_pending_photo_sections()
returns table(store_code text, month text, section text, status text)
language sql stable security definer set search_path = public as $$
  select st.code, s.month, ph.section, ph.status
  from public.photos ph
  join public.submissions s on s.id = ph.submission_id
  join public.stores st on st.id = ph.store_id
  where ph.status in ('retake','pending')
    and s.status in ('pending','retake_pending')
    and ph.section is not null
    and exists (select 1 from public.photos a
                where a.submission_id = s.id and a.status = 'approved');
$$;
grant execute on function public.get_pending_photo_sections() to anon, authenticated;

-- Verify (rows only when a partially-approved submission has retake pending)
select * from public.get_pending_photo_sections();
