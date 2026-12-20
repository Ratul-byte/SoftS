-- Restricted researcher role.
-- Only triozentlab@gmail.com may receive the researcher role.

alter table public.participants
  add column role text not null default 'participant'
  check (role in ('participant', 'researcher'));

update public.participants
   set role = 'researcher'
 where id in (
   select id
     from auth.users
    where lower(email) = 'triozentlab@gmail.com'
 );

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_username text := nullif(btrim(new.raw_user_meta_data ->> 'username'), '');
  v_problem text;
begin
  if v_username is null then
    v_username := 'user_' || substr(md5(new.id::text), 1, 8);
  else
    v_problem := public.username_problem(v_username);
    if v_problem is not null then
      raise exception '%', v_problem using errcode = '22023';
    end if;
  end if;

  insert into public.participants (id, username, role)
  values (
    new.id,
    v_username,
    case
      when lower(coalesce(new.email, '')) = 'triozentlab@gmail.com'
      then 'researcher'
      else 'participant'
    end
  );
  return new;
exception
  when unique_violation then
    raise exception 'That username is already taken.' using errcode = '23505';
end;
$$;

create function public.is_researcher()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    coalesce(lower(auth.jwt() ->> 'email'), '') = 'triozentlab@gmail.com'
    and exists (
      select 1
      from public.participants p
      where p.id = auth.uid()
        and p.role = 'researcher'
    );
$$;

revoke execute on function public.is_researcher() from public, anon, authenticated;
grant execute on function public.is_researcher() to authenticated;

-- Researchers may read study data while ordinary participants remain restricted to their own rows.
create policy participants_select_researcher on public.participants
  for select to authenticated using (public.is_researcher());
create policy sessions_select_researcher on public.study_sessions
  for select to authenticated using (public.is_researcher());
create policy state_select_researcher on public.session_state
  for select to authenticated using (public.is_researcher());
create policy ai_select_researcher on public.ai_interactions
  for select to authenticated using (public.is_researcher());
create policy submissions_select_researcher on public.submissions
  for select to authenticated using (public.is_researcher());
create policy runs_select_researcher on public.execution_runs
  for select to authenticated using (public.is_researcher());
create policy events_select_researcher on public.interaction_events
  for select to authenticated using (public.is_researcher());
create policy achievements_select_researcher on public.participant_achievements
  for select to authenticated using (public.is_researcher());
create policy consent_select_researcher on public.consent_records
  for select to authenticated using (public.is_researcher());
