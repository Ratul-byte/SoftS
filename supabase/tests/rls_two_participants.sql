-- Two-participant RLS check. Run in the Supabase SQL editor (as postgres) AFTER the migrations.
-- Everything happens inside one transaction that is rolled back, so no data is left behind.
-- Each failed expectation raises an exception with a clear message; reaching the final
-- NOTICE means every check passed.

begin;

insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@rls-test.local'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@rls-test.local');

-- The signup trigger must have created both participant rows.
do $$ begin
  assert (select count(*) from public.participants
           where id in ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')) = 2,
         'signup trigger did not create participants';
end $$;

-- ===== Act as participant A =====
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);

-- A cannot start a session without consent.
do $$ begin
  begin
    perform public.create_study_session('6f1c2a10-0000-4000-8000-000000000001');
    raise exception 'FAIL: session created without consent';
  exception when insufficient_privilege then null;
  end;
end $$;

insert into public.consent_records (consent_version, consent_status) values ('v1', 'granted');
select public.create_study_session('6f1c2a10-0000-4000-8000-000000000001');

-- A cannot insert a session directly (condition assignment is server-side).
do $$ begin
  begin
    insert into public.study_sessions (participant_id, condition_id, task_id, task_version_id)
    values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'C', 'mission-01', '6f1c2a10-0000-4000-8000-000000000001');
    raise exception 'FAIL: client inserted a session directly';
  exception when insufficient_privilege then null;
  end;
end $$;

-- A can log an event, and cannot set the server timestamp.
insert into public.interaction_events (session_id, event_type, event_payload)
select id, 'session_started', '{}'::jsonb from public.study_sessions;
do $$ begin
  begin
    insert into public.interaction_events (session_id, event_type, server_timestamp)
    select id, 'forged', now() - interval '1 day' from public.study_sessions;
    raise exception 'FAIL: client set server_timestamp';
  exception when insufficient_privilege then null;
  end;
end $$;

-- A cannot write AI logs or execution runs (server-only).
do $$ begin
  begin
    insert into public.ai_interactions (session_id, participant_id, prompt)
    select id, participant_id, 'x' from public.study_sessions;
    raise exception 'FAIL: client wrote ai_interactions';
  exception when insufficient_privilege then null;
  end;
end $$;

do $$ begin
  assert (select count(*) from public.study_sessions) = 1, 'A should see exactly 1 session';
  assert (select count(*) from public.consent_records) = 1, 'A should see exactly 1 consent record';
end $$;

-- A cannot read the experimental conditions table (would reveal the assigned arm).
do $$ begin
  begin
    perform 1 from public.conditions;
    raise exception 'FAIL: client can read conditions';
  exception when insufficient_privilege then null;
  end;
end $$;

-- Remember A's session id for B's forgery attempt below.
select set_config('test.a_session', (select id::text from public.study_sessions), false);

-- ===== Act as participant B =====
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","role":"authenticated"}', true);

do $$
declare n integer;
begin
  assert (select count(*) from public.study_sessions)     = 0, 'B can see A sessions';
  assert (select count(*) from public.consent_records)    = 0, 'B can see A consent';
  assert (select count(*) from public.interaction_events) = 0, 'B can see A events';
  assert (select count(*) from public.session_state)      = 0, 'B can see A session state';
  assert (select count(*) from public.participants)       = 1, 'B should see only own participant row';

  update public.participants set display_name = 'hijacked-name'
   where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  get diagnostics n = row_count;
  assert n = 0, 'B updated A participant row';
end $$;

-- B cannot log events into A's session (neither as B nor pretending to be A).
do $$ begin
  begin
    insert into public.interaction_events (participant_id, session_id, event_type)
    values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', current_setting('test.a_session')::uuid, 'forged');
    raise exception 'FAIL: B logged an event into A session';
  exception when insufficient_privilege or foreign_key_violation then null;
  end;
  begin
    insert into public.interaction_events (participant_id, session_id, event_type)
    values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', current_setting('test.a_session')::uuid, 'forged');
    raise exception 'FAIL: B impersonated A';
  exception when insufficient_privilege or foreign_key_violation then null;
  end;
end $$;

-- Usernames: unique case-insensitively, validated, and checkable before sign-up.
insert into auth.users (id, email, raw_user_meta_data)
values ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@rls-test.local', '{"username":"Alice_1"}'::jsonb);
do $$ begin
  assert (select username from public.participants where id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc') = 'Alice_1',
         'username from sign-up metadata was not stored';
  assert public.is_username_available('alice_1') = false, 'taken username reported as available';
  assert public.is_username_available('ab') = false, 'too-short username reported as available';
  assert public.is_username_available('free_name') = true, 'free username reported as unavailable';
  begin
    insert into auth.users (id, email, raw_user_meta_data)
    values ('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'd@rls-test.local', '{"username":"ALICE_1"}'::jsonb);
    raise exception 'FAIL: duplicate username (different case) was accepted';
  exception when unique_violation then null;
  end;
  begin
    insert into auth.users (id, email, raw_user_meta_data)
    values ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee', 'e@rls-test.local', '{"username":"bad name!"}'::jsonb);
    raise exception 'FAIL: invalid username was accepted';
  exception when invalid_parameter_value then null;
  end;
end $$;

-- The public leaderboard must not expose a participant who has not opted in.
reset role;
do $$ begin
  assert (select count(*) from public.public_leaderboard) = 0, 'leaderboard leaked a non-opted-in participant';
end $$;

rollback;

do $$ begin raise notice 'RLS checks completed (transaction rolled back).'; end $$;
