-- Remove broad cache visibility and non-application SQL privileges.
-- CRUD grants remain governed by the existing per-table RLS policies.

drop policy if exists "Cache is viewable by all users"
  on public.new_episodes_cache;

revoke truncate, references, trigger
  on all tables in schema public
  from anon, authenticated;

alter default privileges for role postgres in schema public
  revoke truncate, references, trigger on tables
  from anon, authenticated;
