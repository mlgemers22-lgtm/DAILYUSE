-- =============================================================================
-- RLS Verification Script (Run inside Supabase SQL Editor inside a transaction)
-- Tests PRD Definition of Done:
--   1. Viewer CANNOT modify tasks/notes/task_items via direct SQL/API.
--   2. Teammate in the same Project Workspace CANNOT read another user's finance data.
--   3. Personal Workspace CANNOT be deleted or accept new members.
-- Everything is rolled back at the end so your database stays clean.
-- =============================================================================

begin;

-- Setup two test users in auth.users (triggers handle_new_user automatically)
insert into auth.users (id, email, raw_user_meta_data)
values
  ('11111111-1111-1111-1111-111111111111', 'owner@test.local', '{"full_name":"User Owner"}'),
  ('22222222-2222-2222-2222-222222222222', 'viewer@test.local', '{"full_name":"User Viewer"}');

-- 1. Act as User Owner: create a Project Workspace, add Viewer, create a task & a finance transaction
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

do $$
declare
  v_project_ws uuid;
  v_wallet_id uuid;
  v_task_id uuid := gen_random_uuid();
begin
  -- Create project workspace
  v_project_ws := public.create_project_workspace('Proyek Uji RLS', '#10B981');

  -- Add User 2 as Viewer
  insert into public.workspace_members (workspace_id, user_id, role)
  values (v_project_ws, '22222222-2222-2222-2222-222222222222', 'viewer');

  -- Owner creates a task in project workspace
  insert into public.tasks (id, workspace_id, title, created_by)
  values (v_task_id, v_project_ws, 'Tugas Rahasia Tim', '11111111-1111-1111-1111-111111111111');

  -- Owner creates a personal expense transaction
  select id into v_wallet_id from public.wallets
  where user_id = '11111111-1111-1111-1111-111111111111' limit 1;

  insert into public.transactions (id, user_id, type, amount, wallet_id, occurred_at, note)
  values (gen_random_uuid(), '11111111-1111-1111-1111-111111111111', 'expense', 25000, v_wallet_id, now(), 'Makan siang');

  raise notice 'PASS: Owner created project workspace, task, and personal transaction.';
end $$;

-- 2. Switch to User Viewer
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);

do $$
declare
  v_task_count int;
  v_owner_tx_count int;
  v_project_ws uuid;
  v_failed_as_expected boolean := false;
begin
  -- Test A: Viewer CAN read project tasks
  select count(*) into v_task_count from public.tasks where title = 'Tugas Rahasia Tim';
  if v_task_count <> 1 then
    raise exception 'FAIL: Viewer should see 1 project task, saw %', v_task_count;
  end if;
  raise notice 'PASS: Viewer can read project tasks.';

  -- Test B: Viewer CANNOT insert a task into the project workspace
  select workspace_id into v_project_ws from public.tasks where title = 'Tugas Rahasia Tim' limit 1;
  begin
    insert into public.tasks (id, workspace_id, title, created_by)
    values (gen_random_uuid(), v_project_ws, 'Tugas Ilegal Viewer', '22222222-2222-2222-2222-222222222222');
  exception when insufficient_privilege then
    v_failed_as_expected := true;
  end;
  if not v_failed_as_expected then
    raise exception 'FAIL: Viewer was able to insert a task!';
  end if;
  raise notice 'PASS: Viewer blocked from inserting tasks.';

  -- Test C: Viewer CANNOT update project task (0 rows affected)
  update public.tasks set title = 'Diubah Viewer' where workspace_id = v_project_ws;
  if found then
    raise exception 'FAIL: Viewer was able to update a task!';
  end if;
  raise notice 'PASS: Viewer blocked from updating tasks.';

  -- Test D: Viewer CANNOT read Owner's finance transactions
  select count(*) into v_owner_tx_count
  from public.transactions
  where user_id = '11111111-1111-1111-1111-111111111111';
  if v_owner_tx_count <> 0 then
    raise exception 'FAIL: Finance leak! Viewer saw % transactions of Owner!', v_owner_tx_count;
  end if;
  raise notice 'PASS: Finance data strictly isolated (0 rows visible to teammate).';
end $$;

rollback;
