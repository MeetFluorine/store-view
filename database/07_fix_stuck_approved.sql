-- ============================================================
-- Store View — one-time fix for stuck submissions
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent).
--
-- Symptom: submission shows in Pending Submissions, review page
-- says "Nothing to review — 17 photos already approved and live,
-- 0 retake pending", with no way to approve/close it.
-- Cause: checklist-only correction was resubmitted after all
-- photos were already approved, so status stayed 'pending'.
--
-- This closes ONLY submissions where every photo is approved
-- and no checklist correction is pending. Partial / retake
-- submissions are untouched.
-- ============================================================

update public.submissions s
set status = 'approved',
    retake_token = null,
    reviewed_at = now()
where s.status in ('pending', 'retake_pending')
  and exists (select 1 from public.photos ph
              where ph.submission_id = s.id)
  and not exists (select 1 from public.photos ph
                  where ph.submission_id = s.id
                    and ph.status is distinct from 'approved')
  and not exists (select 1
                  from jsonb_array_elements(coalesce(s.checklist, '[]'::jsonb)) c
                  where (c->>'correction')::boolean is true);

-- Verify: Kalapatti (CBE_DS_Kalapatti) should now read 'approved',
-- and no stuck rows should remain.
select store_code, month, status, submitted_by
from public.submissions
order by created_at desc
limit 20;

-- ============================================================
-- Checklist correction re-review (23 Dec 2026)
-- Root cause of Kalapatti stuck state: submit_retake cleared
-- correction flags on resubmit, so corrected checklist items
-- never came back to the manager and status stayed 'pending'
-- with 0 photos to review.
-- Fix: resubmitted items keep correction=true and get
-- correction_status='corrected_pending_review' until the
-- manager approves/retakes them in Submit Review.
-- Manager flagging sets correction_status='pending_store'
-- (client-side); approving sets 'approved' (client-side).
-- ============================================================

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

  for item in select * from jsonb_array_elements(coalesce(p_photos,'[]'::jsonb))
  loop
    update public.photos
       set storage_path = item->>'storage_path',
           status = 'pending', review_remark = null
     where id = (item->>'photo_id')::uuid
       and submission_id = v_sub.id and status = 'retake';
  end loop;

  -- Merge corrected values but KEEP the correction open for
  -- manager re-review (do not clear the flag here).
  if p_checklist is not null and jsonb_array_length(p_checklist) > 0 then
    update public.submissions s set checklist = (
      select jsonb_agg(
        case when u.item is not null then
          c || jsonb_build_object(
            'available', u.available, 'qty', u.qty,
            'correction', true,
            'correction_status', 'corrected_pending_review')
        else c end)
      from jsonb_array_elements(s.checklist) c
      left join jsonb_to_recordset(p_checklist)
        as u(item text, available boolean, qty numeric)
        on u.item = c->>'item')
    where s.id = v_sub.id;
  end if;

  update public.submissions
     set status = 'pending', retake_token = null
   where id = v_sub.id;

  select circle into v_circle from public.stores where id = v_sub.store_id;
  return jsonb_build_object('ok', true, 'circle', v_circle,
                            'submission_id', v_sub.id);
end;
$$;
grant execute on function public.submit_retake(uuid, jsonb, jsonb) to anon, authenticated;

-- Retake page must show only items still awaiting the store user,
-- not items already corrected and awaiting manager review.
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
      where (c->>'correction')::boolean is true
        and coalesce(c->>'correction_status','') <> 'corrected_pending_review'), '[]'::jsonb)
  ) end
  from (select 1) x
  left join public.submissions s
    on s.retake_token = p_token and s.status = 'retake_pending'
  left join public.stores st on st.id = s.store_id;
$$;
grant execute on function public.get_retake_submission(uuid) to anon, authenticated;
