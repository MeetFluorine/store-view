-- 13: Fix Cache-Control on existing store-photos objects (28 Dec 2026)
-- Why: all 636 originals were uploaded before cacheControl was added to
-- the upload code (27 Dec), and backfilled thumbnails also landed with
-- metadata cacheControl = no-cache. Public URLs therefore serve
-- "Cache-Control: private, no-cache" and every repeat view re-downloads
-- from Supabase origin (egress). Bucket is already public = true.
-- New uploads already send cacheControl 31536000 from index.html.
-- Run once in Supabase Dashboard > SQL Editor (Store-view project).

-- 1) Check current state (optional, read-only)
select metadata->>'cacheControl' as cache_control, count(*)
from storage.objects
where bucket_id = 'store-photos'
group by 1;

-- 2) Set long cache on every existing object (photos are immutable:
--    retake/admin upload creates a new path, delete removes the object)
update storage.objects
set metadata = jsonb_set(
      coalesce(metadata, '{}'::jsonb),
      '{cacheControl}',
      '"public, max-age=31536000, immutable"'::jsonb
    )
where bucket_id = 'store-photos';

-- 3) Verify
select metadata->>'cacheControl' as cache_control, count(*)
from storage.objects
where bucket_id = 'store-photos'
group by 1;
