-- Service-role access for the server-side researcher summary API.
-- Supabase's service role also needs table privileges after the locked-down RLS migration.

grant select on
  public.participants,
  public.conditions,
  public.tasks,
  public.task_versions,
  public.study_sessions,
  public.session_state,
  public.ai_interactions,
  public.submissions,
  public.execution_runs,
  public.interaction_events,
  public.participant_achievements,
  public.consent_records
to service_role;
