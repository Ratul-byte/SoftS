-- Reference data mirroring the prototype's demo content. Safe to re-run.

insert into public.conditions (id, label, description) values
  ('A', 'Standard assistant',                    'AI assistant with default behaviour'),
  ('B', 'Assistant with verification prompts',   'AI assistant that prompts the participant to verify'),
  ('C', 'No assistant',                          'Control: AI assistant disabled')
on conflict (id) do nothing;

insert into public.tasks (id, title) values
  ('mission-01', 'Mission 01: The Bug Hunter')
on conflict (id) do nothing;

insert into public.task_versions (id, task_id, version_label) values
  ('6f1c2a10-0000-4000-8000-000000000001', 'mission-01', 'v0.1')
on conflict (id) do nothing;

insert into public.achievement_definitions (id, title, description, criteria, xp) values
  ('first-mission',          'First Mission',          'Complete your first mission.',                    'Submit a solution to any mission.', 100),
  ('test-explorer',         'Test Explorer',          'Perform the required test activities.',           'Run the verification tests at least twice.', 80),
  ('edge-case-explorer',    'Edge-Case Explorer',     'Complete an edge-case verification activity.',    'Run tests after editing code, so edge-case results reflect your change.', 80),
  ('debugging-journey',     'Debugging Journey',      'Complete a repair activity.',                     'A later test run shows fewer failing tests than an earlier run.', 120),
  ('mission-completed',     'Mission Completed',      'Submit a completed mission.',                     'Submit after working through the required stages.', 100),
  ('consistent-contributor','Consistent Contributor', 'Complete all required study stages.',             'Finish every required objective, with or without AI help.', 150)
on conflict (id) do nothing;
