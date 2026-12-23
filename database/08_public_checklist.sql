-- ============================================================
-- Store View — public store checklist on gallery detail page
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent).
--
-- 23 Dec 2026: checklist is now visible to EVERYONE on the
-- normal gallery store detail page (reverses 22 Dec admin-only).
-- This RPC returns ONLY the sanitized checklist (group / item /
-- available / qty) of APPROVED submissions — no submitted-by,
-- no email, no correction flags, no remarks, no retake token.
-- Pending / retake-pending submissions return nothing.
-- ============================================================

create or replace function public.get_public_checklists()
returns table(store_code text, month text, checklist jsonb)
language sql stable security definer set search_path = public as $$
  select st.code, s.month,
    coalesce((
      select jsonb_agg(jsonb_build_object(
        'group', c->>'group',
        'item', c->>'item',
        'available', (c->>'available')::boolean,
        'qty', c->'qty'))
      from jsonb_array_elements(coalesce(s.checklist, '[]'::jsonb)) c
    ), '[]'::jsonb)
  from public.submissions s
  join public.stores st on st.id = s.store_id
  where s.status = 'approved'
    and s.checklist is not null
    and jsonb_array_length(s.checklist) > 0;
$$;
grant execute on function public.get_public_checklists() to anon, authenticated;

-- Verify: one row per approved submission, sanitized checklist only
select store_code, month, jsonb_array_length(checklist) as items
from public.get_public_checklists()
order by store_code, month;
