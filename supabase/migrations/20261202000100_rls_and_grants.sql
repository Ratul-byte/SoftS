-- Row Level Security and privileges.
-- Principles:
--   * Identity is always auth.uid(); a participant id sent by the browser is never trusted.
--   * Anything that decides research outcomes (condition assignment, AI logs, execution results,
--     achievements) is written only by the server with the service role, or by SECURITY DEFINER
--     functions. Participants cannot forge it.
--   * Column-level grants stop clients from setting server-owned columns (e.g. server_timestamp).

alter table public.conditions               enable row level security;
alter table public.tasks                    enable row level security;
alter table public.task_versions            enable row level security;
alter table public.achievement_definitions  enable row level security;
alter table public.participants             enable row level security;
alter table public.consent_records          enable row level security;
alter table public.study_sessions           enable row level security;
alter table public.session_state            enable row level security;
alter table public.ai_interactions          enable row level security;
alter table public.submissions              enable row level security;
alter table public.execution_runs           enable row level security;
alter table public.interaction_events       enable row level security;
alter table public.participant_achievements enable row level security;

-- Start from zero privileges for client roles, then grant only what is needed.
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

grant usage on schema public to anon, authenticated;

-- ---- Reference data (conditions are deliberately NOT readable by participants) ----------------
grant select on public.tasks, public.task_versions, public.achievement_definitions to authenticated;
create policy tasks_read                   on public.tasks                   for select to authenticated using (true);
create policy task_versions_read           on public.task_versions           for select to authenticated using (is_active);
create policy achievement_definitions_read on public.achievement_definitions for select to authenticated using (true);

-- ---- participants ------------------------------------------------------------------------------
grant select on public.participants to authenticated;
grant update (display_name, skill_level, leaderboard_opt_in) on public.participants to authenticated;
create policy participants_select_own on public.participants
  for select to authenticated using (id = auth.uid());
create policy participants_update_own on public.participants
  for update to authenticated
  using (id = auth.uid())
  with check (
    id = auth.uid()
    and (leaderboard_opt_in = false or public.has_active_consent(auth.uid()))
  );

-- ---- consent_records (grant only; withdrawal goes through withdraw_consent()) -------------------
grant select on public.consent_records to authenticated;
grant insert (participant_id, consent_version, consent_status) on public.consent_records to authenticated;
create policy consent_select_own on public.consent_records
  for select to authenticated using (participant_id = auth.uid());
create policy consent_insert_own on public.consent_records
  for insert to authenticated
  with check (participant_id = auth.uid() and consent_status = 'granted');

-- ---- study_sessions (created only through create_study_session()) -------------------------------
grant select on public.study_sessions to authenticated;
grant update (session_status) on public.study_sessions to authenticated;
create policy sessions_select_own on public.study_sessions
  for select to authenticated using (participant_id = auth.uid());
create policy sessions_update_own on public.study_sessions
  for update to authenticated
  using (participant_id = auth.uid())
  with check (participant_id = auth.uid());

-- ---- session_state -------------------------------------------------------------------------------
grant select on public.session_state to authenticated;
grant update (editor_state, active_mission_stage, progress_state) on public.session_state to authenticated;
create policy state_select_own on public.session_state
  for select to authenticated
  using (exists (select 1 from public.study_sessions s
                  where s.id = session_state.session_id and s.participant_id = auth.uid()));
create policy state_update_own on public.session_state
  for update to authenticated
  using (exists (select 1 from public.study_sessions s
                  where s.id = session_state.session_id and s.participant_id = auth.uid()
                    and s.session_status in ('active', 'paused')))
  with check (exists (select 1 from public.study_sessions s
                  where s.id = session_state.session_id and s.participant_id = auth.uid()));

-- ---- ai_interactions: read-only for participants; written by the server (service role) -----------
grant select on public.ai_interactions to authenticated;
create policy ai_select_own on public.ai_interactions
  for select to authenticated using (participant_id = auth.uid());

-- ---- submissions: participants may add snapshots to their own open session --------------------------
grant select on public.submissions to authenticated;
grant insert (session_id, participant_id, task_id, code_reference, language, code_snapshot, submission_status)
  on public.submissions to authenticated;
create policy submissions_select_own on public.submissions
  for select to authenticated using (participant_id = auth.uid());
create policy submissions_insert_own on public.submissions
  for insert to authenticated
  with check (
    participant_id = auth.uid()
    and exists (select 1 from public.study_sessions s
                 where s.id = submissions.session_id
                   and s.participant_id = auth.uid()
                   and s.session_status = 'active')
  );

-- ---- execution_runs: read-only for participants; written by the server (service role) ---------------
grant select on public.execution_runs to authenticated;
create policy runs_select_own on public.execution_runs
  for select to authenticated
  using (exists (select 1 from public.study_sessions s
                  where s.id = execution_runs.session_id and s.participant_id = auth.uid()));

-- ---- interaction_events: insert-only; server_timestamp and event_id are database-generated -----------
grant select on public.interaction_events to authenticated;
grant insert (participant_id, session_id, event_type, event_payload) on public.interaction_events to authenticated;
create policy events_select_own on public.interaction_events
  for select to authenticated using (participant_id = auth.uid());
create policy events_insert_own on public.interaction_events
  for insert to authenticated
  with check (
    participant_id = auth.uid()
    and exists (select 1 from public.study_sessions s
                 where s.id = interaction_events.session_id and s.participant_id = auth.uid())
  );

-- ---- participant_achievements: read-only for participants; awarded by the server ---------------------
grant select on public.participant_achievements to authenticated;
create policy achievements_select_own on public.participant_achievements
  for select to authenticated using (participant_id = auth.uid());

-- ---- Callable functions ---------------------------------------------------------------------------------
grant execute on function public.create_study_session(uuid) to authenticated;
grant execute on function public.withdraw_consent()         to authenticated;
grant execute on function public.has_active_consent(uuid)   to authenticated;

-- ---- Public leaderboard -------------------------------------------------------------------------------------
-- Owner-privileged view (bypasses RLS) that exposes ONLY opted-in, still-consenting participants,
-- and only a pseudonym plus scores. No auth ids, no participant ids, no condition ids.
-- Expects execution_runs.test_summary to contain integer keys "passed" and "total".
create view public.public_leaderboard as
select
  p.display_name,
  ss.task_id,
  ss.task_version_id,
  (r.test_summary ->> 'passed')::integer as tests_passed,
  (r.test_summary ->> 'total')::integer  as tests_total,
  ss.completed_at
from public.study_sessions ss
join public.participants p on p.id = ss.participant_id
join lateral (
  select er.test_summary
    from public.execution_runs er
    join public.submissions sub
      on sub.submission_id = er.submission_id and sub.session_id = er.session_id
   where sub.session_id = ss.id and sub.submission_status = 'final'
   order by er.created_at desc
   limit 1
) r on true
where ss.session_status = 'completed'
  and p.leaderboard_opt_in
  and p.display_name is not null
  and public.has_active_consent(p.id);

revoke all on public.public_leaderboard from public;
grant select on public.public_leaderboard to anon, authenticated;
