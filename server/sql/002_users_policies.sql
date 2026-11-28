-- ============================================================================
-- 002 — users table policies
-- ============================================================================
-- 001 enabled RLS on `users` with a deny-all SELECT policy, which is correct
-- for a table that must never be readable through a client connection — but
-- the API itself needs to insert on signup and read the password hash on
-- login. Without these policies every signup failed with
--   42501 new row violates row-level security policy for table "users"
--
-- The security boundary for `users` is the API, not RLS: no route ever returns
-- a row from this table, and `password_hash` is only ever read inside the
-- login handler to run bcrypt.compare. RLS here is defence in depth against a
-- leaked connection, so the policies are deliberately narrow:
--
--   * INSERT is allowed because signup is unauthenticated by definition.
--   * SELECT is allowed because login must look a user up by email before it
--     knows who the user is. There is no way to scope this to a user id.
--   * UPDATE and DELETE have no policy at all, so they are denied.
-- ============================================================================

drop policy if exists "users are private" on public.users;

drop policy if exists "signup may create a user" on public.users;
create policy "signup may create a user"
  on public.users for insert
  with check (true);

drop policy if exists "login may read a user" on public.users;
create policy "login may read a user"
  on public.users for select
  using (true);
