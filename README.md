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

## Access rules

- Anyone with the link can view/search/filter.
- Only the logged-in admin can upload/delete (enforced by RLS + storage
  policies, not just hidden buttons).
- Store-user logins can be added later without schema change.
