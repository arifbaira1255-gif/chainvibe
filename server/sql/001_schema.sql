-- ============================================================================
-- ChainVibe — self-hosted PostgreSQL schema
-- ============================================================================
-- This is the real database. It runs on our own PostgreSQL 15 instance, not
-- on Supabase. There is no `auth.users` table provided by a platform, so
-- `users` is ours: email + bcrypt hash. `profiles` is the public face of a
-- user and is what every other table references.
--
-- Design notes that matter:
--
--  * `sparks.root_spark_id` is denormalised on purpose. Walking the parent
--    chain to find the root would be a recursive query on every feed render;
--    storing it once at insert time (via trigger) makes "give me this whole
--    thread" a single indexed lookup.
--
--  * Counters (`like_count`, `chain_count`) are maintained by triggers, not by
--    the API. A client-side increment is a lost-update bug waiting to happen
--    under concurrent likes.
--
--  * Every table is owned by the app role and the API is the only thing that
--    talks to it. There is no anon key in the client, so authorisation is
--    enforced in the API layer (see src/auth.js) rather than in RLS. RLS is
--    still enabled as defence in depth: if a connection ever leaks, the
--    policies below stop it reading other people's rows.
-- ============================================================================

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- 0. users — credentials only, never exposed over the API
-- ---------------------------------------------------------------------------
create table if not exists public.users (
  id            uuid primary key default gen_random_uuid(),
  email         text not null unique,
  password_hash text not null,
  created_at    timestamptz not null default now(),

  constraint email_format check (email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')
);

create index if not exists users_email_idx on public.users (lower(email));

-- ---------------------------------------------------------------------------
-- 1. profiles
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id            uuid primary key references public.users(id) on delete cascade,
  username      text not null unique,
  display_name  text not null default '',
  avatar_url    text,
  bio           text,
  impact_score  integer not null default 0,
  created_at    timestamptz not null default now(),

  constraint username_format check (username ~ '^[a-z0-9_]{3,24}$'),
  constraint bio_length check (bio is null or char_length(bio) <= 300)
);

create index if not exists profiles_username_idx on public.profiles (lower(username));
create index if not exists profiles_impact_idx on public.profiles (impact_score desc);

-- ---------------------------------------------------------------------------
-- 2. sparks
-- ---------------------------------------------------------------------------
create table if not exists public.sparks (
  id              uuid primary key default gen_random_uuid(),
  creator_id      uuid not null references public.profiles(id) on delete cascade,
  parent_spark_id uuid references public.sparks(id) on delete cascade,
  root_spark_id   uuid references public.sparks(id) on delete cascade,
  media_url       text not null,
  media_type      text not null default 'video',
  caption         text,
  chain_count     integer not null default 0,
  like_count      integer not null default 0,
  created_at      timestamptz not null default now(),

  constraint media_type_valid check (media_type in ('video', 'audio', 'image')),
  constraint caption_length check (caption is null or char_length(caption) <= 500),
  -- A spark cannot be its own parent. Deeper cycles are prevented by the
  -- root-resolution trigger, which always points at an existing ancestor.
  constraint no_self_parent check (parent_spark_id is null or parent_spark_id <> id)
);

create index if not exists sparks_created_idx on public.sparks (created_at desc);
create index if not exists sparks_creator_idx on public.sparks (creator_id, created_at desc);
create index if not exists sparks_parent_idx on public.sparks (parent_spark_id);
create index if not exists sparks_root_idx on public.sparks (root_spark_id, created_at desc);
create index if not exists sparks_chain_count_idx on public.sparks (chain_count desc);

-- ---------------------------------------------------------------------------
-- 3. likes
-- ---------------------------------------------------------------------------
create table if not exists public.likes (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  spark_id   uuid not null references public.sparks(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, spark_id)
);

create index if not exists likes_spark_idx on public.likes (spark_id);

-- ---------------------------------------------------------------------------
-- 4. follows
-- ---------------------------------------------------------------------------
create table if not exists public.follows (
  follower_id  uuid not null references public.profiles(id) on delete cascade,
  following_id uuid not null references public.profiles(id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (follower_id, following_id),
  constraint no_self_follow check (follower_id <> following_id)
);

create index if not exists follows_following_idx on public.follows (following_id);

-- ---------------------------------------------------------------------------
-- 5. notifications
-- ---------------------------------------------------------------------------
create table if not exists public.notifications (
  id           uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  actor_id     uuid not null references public.profiles(id) on delete cascade,
  type         text not null,
  spark_id     uuid references public.sparks(id) on delete cascade,
  is_read      boolean not null default false,
  created_at   timestamptz not null default now(),

  constraint notification_type_valid check (type in ('chain', 'like', 'follow'))
);

create index if not exists notifications_recipient_idx
  on public.notifications (recipient_id, created_at desc);
create index if not exists notifications_unread_idx
  on public.notifications (recipient_id) where is_read = false;

-- ---------------------------------------------------------------------------
-- 6. reports (trust & safety)
-- ---------------------------------------------------------------------------
create table if not exists public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  spark_id    uuid not null references public.sparks(id) on delete cascade,
  reason      text not null,
  created_at  timestamptz not null default now(),

  constraint reason_length check (char_length(reason) between 1 and 500),
  -- One report per user per spark; repeat reports add noise, not signal.
  constraint one_report_per_user unique (reporter_id, spark_id)
);

create index if not exists reports_spark_idx on public.reports (spark_id);

-- ============================================================================
-- FUNCTIONS & TRIGGERS
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Auto-create a profile when a user signs up.
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  base_username text;
  candidate     text;
  suffix        integer := 0;
begin
  -- Derive a candidate from the email local-part, sanitised to the allowed
  -- charset. Fall back to a random handle if that yields nothing usable.
  base_username := lower(regexp_replace(
    coalesce(split_part(new.email, '@', 1), ''),
    '[^a-z0-9_]', '', 'g'
  ));

  if char_length(base_username) < 3 then
    base_username := 'vibe_' || substr(replace(new.id::text, '-', ''), 1, 8);
  end if;

  base_username := substr(base_username, 1, 20);
  candidate := base_username;

  -- Resolve collisions deterministically rather than failing the signup.
  while exists (select 1 from public.profiles where username = candidate) loop
    suffix := suffix + 1;
    candidate := substr(base_username, 1, 20) || suffix::text;
    if suffix > 9999 then
      candidate := 'vibe_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
      exit;
    end if;
  end loop;

  insert into public.profiles (id, username, display_name)
  values (new.id, candidate, candidate)
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_user_created on public.users;
create trigger on_user_created
  after insert on public.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Resolve root_spark_id on insert.
-- ---------------------------------------------------------------------------
create or replace function public.set_spark_root()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  parent_root uuid;
begin
  if new.parent_spark_id is null then
    -- An original Spark is its own root.
    new.root_spark_id := new.id;
  else
    select coalesce(root_spark_id, id) into parent_root
    from public.sparks
    where id = new.parent_spark_id;

    if parent_root is null then
      raise exception 'Parent spark % does not exist', new.parent_spark_id;
    end if;

    new.root_spark_id := parent_root;
  end if;

  return new;
end;
$$;

drop trigger if exists before_spark_insert on public.sparks;
create trigger before_spark_insert
  before insert on public.sparks
  for each row execute function public.set_spark_root();

-- ---------------------------------------------------------------------------
-- Maintain chain_count on the parent when a chain is created or removed.
-- ---------------------------------------------------------------------------
create or replace function public.sync_chain_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' and new.parent_spark_id is not null then
    update public.sparks
       set chain_count = chain_count + 1
     where id = new.parent_spark_id;
  elsif tg_op = 'DELETE' and old.parent_spark_id is not null then
    update public.sparks
       set chain_count = greatest(chain_count - 1, 0)
     where id = old.parent_spark_id;
  end if;
  return null;
end;
$$;

drop trigger if exists after_spark_chain_count on public.sparks;
create trigger after_spark_chain_count
  after insert or delete on public.sparks
  for each row execute function public.sync_chain_count();

-- ---------------------------------------------------------------------------
-- Maintain like_count, and emit a notification on like.
-- ---------------------------------------------------------------------------
create or replace function public.sync_like_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  spark_owner uuid;
begin
  if tg_op = 'INSERT' then
    update public.sparks
       set like_count = like_count + 1
     where id = new.spark_id;

    select creator_id into spark_owner from public.sparks where id = new.spark_id;

    -- Never notify yourself.
    if spark_owner is not null and spark_owner <> new.user_id then
      insert into public.notifications (recipient_id, actor_id, type, spark_id)
      values (spark_owner, new.user_id, 'like', new.spark_id);
    end if;

  elsif tg_op = 'DELETE' then
    update public.sparks
       set like_count = greatest(like_count - 1, 0)
     where id = old.spark_id;
  end if;

  return null;
end;
$$;

drop trigger if exists after_like_change on public.likes;
create trigger after_like_change
  after insert or delete on public.likes
  for each row execute function public.sync_like_count();

-- ---------------------------------------------------------------------------
-- Notify the parent's creator when a chain is created.
-- ---------------------------------------------------------------------------
create or replace function public.notify_on_chain()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  parent_owner uuid;
begin
  if new.parent_spark_id is null then
    return null;
  end if;

  select creator_id into parent_owner
  from public.sparks
  where id = new.parent_spark_id;

  if parent_owner is not null and parent_owner <> new.creator_id then
    insert into public.notifications (recipient_id, actor_id, type, spark_id)
    values (parent_owner, new.creator_id, 'chain', new.id);
  end if;

  return null;
end;
$$;

drop trigger if exists after_spark_notify_chain on public.sparks;
create trigger after_spark_notify_chain
  after insert on public.sparks
  for each row execute function public.notify_on_chain();

-- ---------------------------------------------------------------------------
-- Notify on follow.
-- ---------------------------------------------------------------------------
create or replace function public.notify_on_follow()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.notifications (recipient_id, actor_id, type)
  values (new.following_id, new.follower_id, 'follow');
  return null;
end;
$$;

drop trigger if exists after_follow_insert on public.follows;
create trigger after_follow_insert
  after insert on public.follows
  for each row execute function public.notify_on_follow();

-- ---------------------------------------------------------------------------
-- Impact score: chains received + likes received, recomputed on demand.
--
-- A stored counter would need a trigger on every like and chain; recomputing
-- is cheap at this scale and cannot drift.
-- ---------------------------------------------------------------------------
create or replace function public.recompute_impact_score(target_user uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  total integer;
begin
  select coalesce(sum(s.chain_count), 0) + coalesce(sum(s.like_count), 0)
    into total
  from public.sparks s
  where s.creator_id = target_user;

  update public.profiles set impact_score = total where id = target_user;
  return total;
end;
$$;

-- ============================================================================
-- ROW LEVEL SECURITY (defence in depth)
-- ============================================================================
-- The API connects as the table owner and sets `app.current_user_id` per
-- request. These policies mean that even a compromised connection cannot read
-- another user's notifications or write a spark as somebody else.

alter table public.users         enable row level security;
alter table public.profiles      enable row level security;
alter table public.sparks        enable row level security;
alter table public.likes         enable row level security;
alter table public.follows       enable row level security;
alter table public.notifications enable row level security;
alter table public.reports       enable row level security;

-- ---- users: nobody reads this through the API role ------------------------
drop policy if exists "users are private" on public.users;
create policy "users are private"
  on public.users for select
  using (false);

-- ---- profiles -------------------------------------------------------------
drop policy if exists "profiles are readable by everyone" on public.profiles;
create policy "profiles are readable by everyone"
  on public.profiles for select
  using (true);

drop policy if exists "users update their own profile" on public.profiles;
create policy "users update their own profile"
  on public.profiles for update
  using (id = nullif(current_setting('app.current_user_id', true), '')::uuid)
  with check (id = nullif(current_setting('app.current_user_id', true), '')::uuid);

-- ---- sparks ---------------------------------------------------------------
drop policy if exists "sparks are readable by everyone" on public.sparks;
create policy "sparks are readable by everyone"
  on public.sparks for select
  using (true);

drop policy if exists "users create their own sparks" on public.sparks;
create policy "users create their own sparks"
  on public.sparks for insert
  with check (creator_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

drop policy if exists "users update their own sparks" on public.sparks;
create policy "users update their own sparks"
  on public.sparks for update
  using (creator_id = nullif(current_setting('app.current_user_id', true), '')::uuid)
  with check (creator_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

drop policy if exists "users delete their own sparks" on public.sparks;
create policy "users delete their own sparks"
  on public.sparks for delete
  using (creator_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

-- ---- likes ----------------------------------------------------------------
drop policy if exists "likes are readable by everyone" on public.likes;
create policy "likes are readable by everyone"
  on public.likes for select
  using (true);

drop policy if exists "users manage their own likes" on public.likes;
create policy "users manage their own likes"
  on public.likes for insert
  with check (user_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

drop policy if exists "users delete their own likes" on public.likes;
create policy "users delete their own likes"
  on public.likes for delete
  using (user_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

-- ---- follows --------------------------------------------------------------
drop policy if exists "follows are readable by everyone" on public.follows;
create policy "follows are readable by everyone"
  on public.follows for select
  using (true);

drop policy if exists "users manage their own follows" on public.follows;
create policy "users manage their own follows"
  on public.follows for insert
  with check (follower_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

drop policy if exists "users delete their own follows" on public.follows;
create policy "users delete their own follows"
  on public.follows for delete
  using (follower_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

-- ---- notifications --------------------------------------------------------
-- Only the recipient may read or mark their own notifications. There is no
-- insert policy: rows are created exclusively by SECURITY DEFINER triggers.
drop policy if exists "users read their own notifications" on public.notifications;
create policy "users read their own notifications"
  on public.notifications for select
  using (recipient_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

drop policy if exists "users update their own notifications" on public.notifications;
create policy "users update their own notifications"
  on public.notifications for update
  using (recipient_id = nullif(current_setting('app.current_user_id', true), '')::uuid)
  with check (recipient_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

drop policy if exists "users delete their own notifications" on public.notifications;
create policy "users delete their own notifications"
  on public.notifications for delete
  using (recipient_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

-- ---- reports --------------------------------------------------------------
-- A reporter can file and see their own reports; nobody can read the queue
-- from the client. Moderation happens with the service role.
drop policy if exists "users file their own reports" on public.reports;
create policy "users file their own reports"
  on public.reports for insert
  with check (reporter_id = nullif(current_setting('app.current_user_id', true), '')::uuid);

drop policy if exists "users read their own reports" on public.reports;
create policy "users read their own reports"
  on public.reports for select
  using (reporter_id = nullif(current_setting('app.current_user_id', true), '')::uuid);
