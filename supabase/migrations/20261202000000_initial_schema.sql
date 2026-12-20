-- AI Developer Quest: initial schema (tables, constraints, indexes, triggers, functions).
-- Row Level Security and grants live in the next migration.
-- Units: response_latency and execution_time are INTEGER MILLISECONDS.

-- ---------------------------------------------------------------------------
-- Reference tables (referenced by the spec but not defined in it)
-- ---------------------------------------------------------------------------
create table public.conditions (
  id          text primary key,                 -- opaque ids such as 'A', 'B', 'C'
  label       text not null,
  description text,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);

create table public.tasks (
  id          text primary key,                 -- e.g. 'mission-01'
  title       text not null,
  created_at  timestamptz not null default now()
);

create table public.task_versions (
  id            uuid primary key default gen_random_uuid(),
  task_id       text not null references public.tasks (id),
  version_label text not null,                  -- e.g. 'v0.1'
  is_active     boolean not null default true,
  created_at    timestamptz not null default now(),
  unique (task_id, version_label),
  unique (id, task_id)                          -- lets sessions prove version belongs to task
);

create table public.achievement_definitions (
  id          text primary key,                 -- e.g. 'first-mission'
  title       text not null,
  description text not null,
  criteria    text not null,
  xp          integer not null default 0 check (xp >= 0)
);

-- ---------------------------------------------------------------------------
-- 1. participants
-- ---------------------------------------------------------------------------
create table public.participants (
  id                 uuid primary key references auth.users (id) on delete cascade,
  display_name       text check (display_name is null or char_length(display_name) between 3 and 40),
  skill_level        text check (skill_level in ('beginner', 'intermediate', 'advanced')),
  leaderboard_opt_in boolean not null default false,
  created_at         timestamptz not null default now()
);
create unique index participants_display_name_key
  on public.participants (lower(display_name)) where display_name is not null;

-- ---------------------------------------------------------------------------
-- 2. consent_records (append-only history; withdrawal flips status via function)
-- ---------------------------------------------------------------------------
create table public.consent_records (
  id              uuid primary key default gen_random_uuid(),
  participant_id  uuid not null default auth.uid() references public.participants (id) on delete cascade,
  consent_version text not null check (char_length(consent_version) between 1 and 64),
  consent_status  text not null check (consent_status in ('granted', 'withdrawn')),
  consented_at    timestamptz not null default now(),
  withdrawn_at    timestamptz,
  constraint consent_status_matches_withdrawal check (
    (consent_status = 'granted'   and withdrawn_at is null) or
    (consent_status = 'withdrawn' and withdrawn_at is not null)
  )
);
create index consent_records_participant_idx on public.consent_records (participant_id, consented_at desc);

-- ---------------------------------------------------------------------------
-- 3. study_sessions
-- ---------------------------------------------------------------------------
create table public.study_sessions (
  id              uuid primary key default gen_random_uuid(),
  participant_id  uuid not null references public.participants (id) on delete cascade,
  condition_id    text not null references public.conditions (id),
  task_id         text not null references public.tasks (id),
  task_version_id uuid not null,
  session_status  text not null default 'active'
                  check (session_status in ('active', 'paused', 'completed', 'abandoned')),
  started_at      timestamptz not null default now(),
  paused_at       timestamptz,
  resumed_at      timestamptz,
  completed_at    timestamptz,
  created_at      timestamptz not null default now(),
  constraint study_sessions_task_version_fk
    foreign key (task_version_id, task_id) references public.task_versions (id, task_id),
  -- Targets for composite foreign keys in child tables (same-owner / same-task guarantees).
  constraint study_sessions_id_participant_key unique (id, participant_id),
  constraint study_sessions_id_task_key        unique (id, task_id)
);
create index study_sessions_participant_idx on public.study_sessions (participant_id);
create index study_sessions_condition_idx   on public.study_sessions (condition_id, task_version_id);
-- At most one open (active/paused) session per participant and task.
create unique index study_sessions_one_open_key
  on public.study_sessions (participant_id, task_id) where session_status in ('active', 'paused');

-- ---------------------------------------------------------------------------
-- 4. session_state
-- ---------------------------------------------------------------------------
create table public.session_state (
  session_id           uuid primary key references public.study_sessions (id) on delete cascade,
  editor_state         jsonb not null default '{}'::jsonb,
  active_mission_stage text,
  progress_state       jsonb not null default '{}'::jsonb,
  updated_at           timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- 5. ai_interactions
-- ---------------------------------------------------------------------------
create table public.ai_interactions (
  interaction_id   uuid primary key default gen_random_uuid(),
  session_id       uuid not null,
  participant_id   uuid not null,
  prompt           text not null,
  response         text,                          -- null if the model call failed
  model_name       text,
  model_version    text,
  created_at       timestamptz not null default now(),
  response_latency integer check (response_latency is null or response_latency >= 0), -- ms
  constraint ai_interactions_session_owner_fk
    foreign key (session_id, participant_id)
    references public.study_sessions (id, participant_id) on delete cascade
);
create index ai_interactions_session_idx on public.ai_interactions (session_id, created_at);

-- ---------------------------------------------------------------------------
-- 6. submissions
--    'draft' = snapshot taken when tests are run, 'final' = the submitted solution.
--    This lets every execution run reference the exact code that was executed.
--    language and code_snapshot are additions to the spec (see docs/DATABASE.md).
-- ---------------------------------------------------------------------------
create table public.submissions (
  submission_id     uuid primary key default gen_random_uuid(),
  session_id        uuid not null,
  participant_id    uuid not null default auth.uid(),
  task_id           text not null,
  code_reference    text,
  language          text not null check (language in ('javascript', 'python', 'java', 'cpp')),
  code_snapshot     text,
  submission_status text not null default 'draft' check (submission_status in ('draft', 'final')),
  submitted_at      timestamptz not null default now(),
  constraint submissions_has_code check (code_snapshot is not null or code_reference is not null),
  constraint submissions_session_owner_fk
    foreign key (session_id, participant_id)
    references public.study_sessions (id, participant_id) on delete cascade,
  constraint submissions_session_task_fk
    foreign key (session_id, task_id)
    references public.study_sessions (id, task_id) on delete cascade,
  constraint submissions_id_session_key unique (submission_id, session_id)
);
create index submissions_session_idx on public.submissions (session_id, submitted_at);
create unique index submissions_one_final_per_session
  on public.submissions (session_id) where submission_status = 'final';

-- ---------------------------------------------------------------------------
-- 7. execution_runs
--    The composite FK guarantees the run's submission belongs to the same session.
-- ---------------------------------------------------------------------------
create table public.execution_runs (
  run_id           uuid primary key default gen_random_uuid(),
  session_id       uuid not null,
  submission_id    uuid not null,
  execution_status text not null check (execution_status in ('completed', 'error', 'timeout')),
  test_summary     jsonb not null default '{}'::jsonb,  -- expected keys: passed, total, results[]
  execution_time   integer check (execution_time is null or execution_time >= 0), -- ms
  created_at       timestamptz not null default now(),
  constraint execution_runs_submission_same_session_fk
    foreign key (submission_id, session_id)
    references public.submissions (submission_id, session_id) on delete cascade
);
create index execution_runs_session_idx    on public.execution_runs (session_id, created_at);
create index execution_runs_submission_idx on public.execution_runs (submission_id);

-- ---------------------------------------------------------------------------
-- 8. interaction_events
-- ---------------------------------------------------------------------------
create table public.interaction_events (
  event_id         bigint generated always as identity primary key,  -- monotonic: orders events
  participant_id   uuid not null default auth.uid(),
  session_id       uuid not null,
  event_type       text not null check (char_length(event_type) between 1 and 64),
  event_payload    jsonb not null default '{}'::jsonb
                   check (octet_length(event_payload::text) <= 32768),
  server_timestamp timestamptz not null default clock_timestamp(),
  constraint interaction_events_session_owner_fk
    foreign key (session_id, participant_id)
    references public.study_sessions (id, participant_id) on delete cascade
);
create index interaction_events_session_idx on public.interaction_events (session_id, server_timestamp);
create index interaction_events_type_idx    on public.interaction_events (event_type);

-- ---------------------------------------------------------------------------
-- 9. participant_achievements
-- ---------------------------------------------------------------------------
create table public.participant_achievements (
  record_id      uuid primary key default gen_random_uuid(),
  participant_id uuid not null references public.participants (id) on delete cascade,
  session_id     uuid,
  achievement_id text not null references public.achievement_definitions (id),
  awarded_at     timestamptz not null default now(),
  unique (participant_id, achievement_id),
  -- Not enforced when session_id is null (MATCH SIMPLE).
  constraint participant_achievements_session_owner_fk
    foreign key (session_id, participant_id)
    references public.study_sessions (id, participant_id) on delete set null (session_id)
);

-- ---------------------------------------------------------------------------
-- Functions and triggers
-- ---------------------------------------------------------------------------

-- Create the participant profile automatically when an auth user is created.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.participants (id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- True when the participant's most recent consent record is 'granted'.
create function public.has_active_consent(p_participant uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select c.consent_status = 'granted'
       from public.consent_records c
      where c.participant_id = p_participant
      order by c.consented_at desc, c.id desc
      limit 1),
    false);
$$;

-- Withdraw consent: marks granted records withdrawn and removes the leaderboard opt-in.
create function public.withdraw_consent()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  update public.consent_records
     set consent_status = 'withdrawn', withdrawn_at = now()
   where participant_id = v_uid and consent_status = 'granted';
  update public.participants set leaderboard_opt_in = false where id = v_uid;
end;
$$;

-- Start a session. Condition assignment happens here, on the server, never in the browser.
-- A participant keeps the same condition for a given task version (between-subjects design);
-- new participants go to the least-filled active condition, ties broken randomly.
create function public.create_study_session(p_task_version_id uuid)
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
  if not public.has_active_consent(v_uid) then
    raise exception 'active research consent is required' using errcode = '42501';
  end if;

  select tv.task_id into v_task_id
    from public.task_versions tv
   where tv.id = p_task_version_id and tv.is_active;
  if v_task_id is null then
    raise exception 'unknown or inactive task version' using errcode = 'P0002';
  end if;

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

-- Session status transitions set their own timestamps; completed/abandoned are terminal.
create function public.study_sessions_apply_status()
returns trigger
language plpgsql
as $$
begin
  if new.session_status is distinct from old.session_status then
    if old.session_status in ('completed', 'abandoned') then
      raise exception 'session is already %', old.session_status using errcode = '23514';
    end if;
    if new.session_status = 'paused' then
      new.paused_at := now();
    elsif new.session_status = 'active' and old.session_status = 'paused' then
      new.resumed_at := now();
    elsif new.session_status = 'completed' then
      new.completed_at := now();
    end if;
  end if;
  return new;
end;
$$;

create trigger study_sessions_status_timestamps
  before update on public.study_sessions
  for each row execute function public.study_sessions_apply_status();

create function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger session_state_touch
  before update on public.session_state
  for each row execute function public.touch_updated_at();
