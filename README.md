# Dedicated Store Arrangement — Store View

Full-stack store photo gallery: search, circle filter, month selection,
admin photo upload by store + circle. Frontend on Cloudflare Workers
(store-view.sdfx.workers.dev), database + photo storage on Supabase.

Until Supabase is configured in `index.html`, the site shows the built-in
December 2026 gallery from `img/`, so the live link never breaks.

## One-time setup

1. Create a NEW Supabase project (separate from airtel-audit).
2. SQL Editor → paste and run `database/01_store_view_schema.sql`
   (tables, storage bucket `store-photos`, policies, 9 seeded stores).
3. Authentication → Users → Add user: create the admin email + password
   (this is the login for the site's "Admin Login" / upload page).
4. Project Settings → API: copy Project URL and anon/publishable key into
   `SUPABASE_URL` / `SUPABASE_ANON_KEY` at the top of the script in
   `index.html`. Commit and push — Cloudflare auto-deploys.
5. Open the site → Admin Login → Upload Photos →
   "Import Dec 2026 Photos" (one-time: moves the existing 107 photos /
   9 stores into the database as December 2026).
6. Monthly update after that: Admin Login → Upload Photos → select store
   (circle auto-fills; new store can be added there) → select month →
   attach photos → Upload. They appear on the site immediately.

## Admin Panel (after login)

Login opens the Admin Panel menu:

- **Dashboard** — store/circle/photo/month counts, quick actions, recent uploads.
- **Upload Photos** — existing upload + one-time Dec 2026 import.
- **Manage Stores** — add store (code/name/circle, new circle inline),
  edit name/circle, delete store with all its photos, month-wise photo counts.
- **Circles** — add circle, rename circle (updates all its stores),
  delete circle (blocked while stores are in it). A new circle with no
  store yet is remembered in the admin's browser until a store uses it.
- **Photos / Delete** — filter by store/month/search, edit captions,
  delete single photos, or bulk-delete a whole store + month batch.

Destructive actions ask for confirmation first. No extra SQL needed —
existing RLS already allows the logged-in admin to write.

## Store submissions (approval-gated)

Run `database/03_submissions.sql` once in the SQL Editor. Then:

- **Submit Photos** (public, no login): store user picks store + month,
  fills the 28-item checklist (Manpower / Assets / Basic Hygiene /
  Consumables, Available/Not Available + qty) and clicks one photo for
  each of the 16 mandatory sections. Form photos are lightly resized in
  the browser (max 1280px, JPEG) so phone photos don't fill storage;
  admin direct uploads stay original quality.
- Submission stays **pending** — nothing shows publicly until admin
  approves in Admin Panel → **Pending Submissions** (badge count shown).
  Approve makes checklist + photos live store-wise/month-wise and
  replaces the previous approved submission for that store-month
  (admin direct uploads are kept). Reject deletes its photos.
- Store detail shows the approved checklist for the selected month
  (✓/✗ + qty) and photos labelled by section.

## Access rules

- Anyone with the link can view/search/filter approved photos only.
- Anyone can submit the form, but only as pending (RLS forces
  `status='pending'`; anon cannot approve/edit/delete).
- Only the logged-in admin can upload directly, approve/reject and
  delete (enforced by RLS + storage policies, not just hidden buttons).
- Store-user logins can be added later without schema change.
