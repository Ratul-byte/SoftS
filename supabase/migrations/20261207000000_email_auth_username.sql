-- Email authentication + unique usernames.
-- Run AFTER the three earlier migrations (which are already applied: do not edit them).
--
-- * participants.username: required, unique (case-insensitive), fixed format, set at sign-up.
-- * handle_new_user(): reads the username from the sign-up metadata; rejects invalid or taken names.
-- * is_username_available(): lets the sign-up form check a name before creating the account.
-- * create_study_session(): now refuses anonymous sessions (a registered email account is required).
--
-- participants.display_name is unchanged: it stays the OPTIONAL pseudonym used on the public
-- leaderboard, so the username (the account handle) is never published unless you decide to.

-- ---------------------------------------------------------------------------
-- 1. username column
-- ---------------------------------------------------------------------------
alter table public.participants add column username text;

-- Backfill any pre-existing rows so the column can be NOT NULL.
update public.participants
   set username = 'user_' || substr(md5(id::text), 1, 8)
 where username is null;

alter table public.participants alter column username set not null;

alter table public.participants
  add constraint participants_username_format
  check (username ~ '^[A-Za-z][A-Za-z0-9_]{2,19}$');

create unique index participants_username_key on public.participants (lower(username));

-- ---------------------------------------------------------------------------
-- 2. Single source of truth for username rules (internal helper)
-- ---------------------------------------------------------------------------
create function public.username_problem(p_username text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when p_username is null or p_username !~ '^[A-Za-z][A-Za-z0-9_]{2,19}$'
      then 'Usernames are 3-20 characters: letters, numbers and underscores, starting with a letter.'
    when lower(p_username) in
         ('admin', 'administrator', 'root', 'system', 'support', 'moderator', 'researcher',
          'anonymous', 'null', 'undefined', 'claude', 'anthropic')
      then 'That username is reserved.'
    else null
  end;
$$;

-- Public pre-check used by the sign-up form (usernames are not secret; the unique index is the
-- real guarantee). SECURITY DEFINER because anonymous visitors cannot read participants.
create function public.is_username_available(p_username text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.username_problem(p_username) is null
     and not exists (select 1 from public.participants p where lower(p.username) = lower(p_username));
$$;

-- New functions get broad default EXECUTE rights in Supabase; lock them down explicitly.
revoke execute on function public.username_problem(text)      from public, anon, authenticated;
revoke execute on function public.is_username_available(text) from public, anon, authenticated;
grant  execute on function public.is_username_available(text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Create the participant (with username) when an auth user is created
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_username text := nullif(btrim(new.raw_user_meta_data ->> 'username'), '');
  v_problem  text;
begin
  if v_username is null then
    -- Users created without a username (e.g. invited from the dashboard) get a placeholder.
    v_username := 'user_' || substr(md5(new.id::text), 1, 8);
  else
    v_problem := public.username_problem(v_username);
    if v_problem is not null then
      raise exception '%', v_problem using errcode = '22023';
    end if;
  end if;

  insert into public.participants (id, username) values (new.id, v_username);
  return new;
exception
  when unique_violation then
    raise exception 'That username is already taken.' using errcode = '23505';
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Sessions require a registered (non-anonymous) account
--    CREATE OR REPLACE keeps the existing EXECUTE grants.
-- ---------------------------------------------------------------------------
create or replace function public.create_study_session(p_task_version_id uuid)
returns public.study_sessions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid       uuid := auth.uid();
  v_task_id   text;
  v_condition text;
  v_session   public.study_sessions;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false) then
    raise exception 'a registered email account is required' using errcode = '42501';
  end if;
  if not public.has_active_consent(v_uid) then
    raise exception 'active research consent is required' using errcode = '42501';
  end if;

  select tv.task_id into v_task_id
    from public.task_versions tv
   where tv.id = p_task_version_id and tv.is_active;
  if v_task_id is null then
    raise exception 'unknown or inactive task version' using errcode = 'P0002';
  end if;

  -- Sticky condition per participant and task version (between-subjects design).
  select s.condition_id into v_condition
    from public.study_sessions s
   where s.participant_id = v_uid and s.task_version_id = p_task_version_id
   order by s.created_at
   limit 1;

  if v_condition is null then
    select c.id into v_condition
      from public.conditions c
     where c.is_active
     order by (select count(*) from public.study_sessions s
                where s.condition_id = c.id and s.task_version_id = p_task_version_id),
              random()
     limit 1;
  end if;
  if v_condition is null then
    raise exception 'no active experimental condition configured' using errcode = 'P0002';
  end if;

  insert into public.study_sessions (participant_id, condition_id, task_id, task_version_id)
  values (v_uid, v_condition, v_task_id, p_task_version_id)
  returning * into v_session;

  insert into public.session_state (session_id) values (v_session.id);
  return v_session;
end;
$$;

-- Usernames are fixed after sign-up: participants keep UPDATE on display_name, skill_level and
-- leaderboard_opt_in only (column grant from the earlier migration), so nothing else is needed here.
