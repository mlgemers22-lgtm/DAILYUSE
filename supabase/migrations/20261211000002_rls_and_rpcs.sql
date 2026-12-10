-- =============================================================================
-- Migration 002: Row Level Security (RLS) Policies & Team RPC Functions
-- Project: DailyUse
-- =============================================================================
-- =============================================================================
-- 1. HELPER FUNCTIONS (SECURITY DEFINER to avoid infinite RLS recursion)
-- =============================================================================
create or replace function public.is_member(ws uuid) returns boolean language sql stable security definer
set search_path = public as $$
select exists (
    select 1
    from public.workspace_members m
    where m.workspace_id = ws
      and m.user_id = auth.uid()
  );
$$;
create or replace function public.can_edit_workspace(ws uuid) returns boolean language sql stable security definer
set search_path = public as $$
select exists (
    select 1
    from public.workspace_members m
    where m.workspace_id = ws
      and m.user_id = auth.uid()
      and m.role in ('owner', 'editor')
  );
$$;
create or replace function public.is_workspace_owner(ws uuid) returns boolean language sql stable security definer
set search_path = public as $$
select exists (
    select 1
    from public.workspace_members m
    where m.workspace_id = ws
      and m.user_id = auth.uid()
      and m.role = 'owner'
  );
$$;
-- =============================================================================
-- 2. GRANT TABLE & FUNCTION PRIVILEGES + ENABLE RLS ON ALL TABLES
-- =============================================================================
grant usage on schema public to authenticated, service_role;

grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on
  public.workspaces,
  public.workspace_members,
  public.workspace_invites,
  public.tasks,
  public.task_items,
  public.notes,
  public.labels,
  public.entity_labels,
  public.wallets,
  public.finance_categories,
  public.transactions,
  public.budgets,
  public.device_tokens
to authenticated;
grant select, insert on public.activity_log to authenticated;

grant all on all tables in schema public to service_role;

alter table public.profiles enable row level security;
alter table public.workspaces enable row level security;
alter table public.workspace_members enable row level security;
alter table public.workspace_invites enable row level security;
alter table public.tasks enable row level security;
alter table public.task_items enable row level security;
alter table public.notes enable row level security;
alter table public.labels enable row level security;
alter table public.entity_labels enable row level security;
alter table public.wallets enable row level security;
alter table public.finance_categories enable row level security;
alter table public.transactions enable row level security;
alter table public.budgets enable row level security;
alter table public.device_tokens enable row level security;
alter table public.activity_log enable row level security;
alter table public.task_notification_throttle enable row level security;
-- =============================================================================
-- 3. PROFILES POLICIES
-- Users can see their own profile and profiles of teammates sharing a workspace.
-- Users can only update their own profile.
-- =============================================================================
create policy profiles_select on public.profiles for
select using (
    id = auth.uid()
    or exists (
      select 1
      from public.workspace_members m1
        join public.workspace_members m2 on m1.workspace_id = m2.workspace_id
      where m1.user_id = auth.uid()
        and m2.user_id = profiles.id
    )
  );
create policy profiles_update_own on public.profiles for
update using (id = auth.uid()) with check (id = auth.uid());
-- =============================================================================
-- 4. WORKSPACES & MEMBERS & INVITES POLICIES
-- =============================================================================
-- Workspaces: members can view; authenticated users can create project workspaces;
-- only owners can update or delete.
create policy workspaces_select on public.workspaces for
select using (public.is_member(id));
create policy workspaces_insert on public.workspaces for
insert with check (
    owner_id = auth.uid()
    and type = 'project'
  );
create policy workspaces_update_owner on public.workspaces for
update using (public.is_workspace_owner(id)) with check (public.is_workspace_owner(id));
create policy workspaces_delete_owner on public.workspaces for delete using (public.is_workspace_owner(id));
-- Workspace Members: members can view; owners can add/update/remove members;
-- any member can remove themselves (leave workspace — trigger blocks sole owner).
create policy workspace_members_select on public.workspace_members for
select using (public.is_member(workspace_id));
create policy workspace_members_insert_owner on public.workspace_members for
insert with check (
    public.is_workspace_owner(workspace_id)
    or (
      -- Allow creator of a newly inserted project workspace to add themselves as owner
      user_id = auth.uid()
      and role = 'owner'
      and exists (
        select 1
        from public.workspaces w
        where w.id = workspace_members.workspace_id
          and w.owner_id = auth.uid()
      )
    )
  );
create policy workspace_members_update_owner on public.workspace_members for
update using (public.is_workspace_owner(workspace_id)) with check (public.is_workspace_owner(workspace_id));
create policy workspace_members_delete on public.workspace_members for delete using (
  public.is_workspace_owner(workspace_id)
  or user_id = auth.uid()
);
-- Workspace Invites: only owners can view, create, revoke invites.
-- Acceptance is handled securely via accept_workspace_invite() RPC.
create policy workspace_invites_owner_all on public.workspace_invites for all using (public.is_workspace_owner(workspace_id)) with check (
  public.is_workspace_owner(workspace_id)
  and invited_by = auth.uid()
  and exists (
    select 1
    from public.workspaces w
    where w.id = workspace_invites.workspace_id
      and w.type = 'project'
      and w.deleted_at is null
  )
);
-- =============================================================================
-- 5. PRODUCTIVITY POLICIES (Owner & Editor can write; Viewer is strictly read-only)
-- =============================================================================
-- Tasks
create policy tasks_select on public.tasks for
select using (public.is_member(workspace_id));
create policy tasks_insert on public.tasks for
insert with check (public.can_edit_workspace(workspace_id));
create policy tasks_update on public.tasks for
update using (public.can_edit_workspace(workspace_id)) with check (public.can_edit_workspace(workspace_id));
create policy tasks_delete on public.tasks for delete using (public.can_edit_workspace(workspace_id));
-- Task Items
create policy task_items_select on public.task_items for
select using (public.is_member(workspace_id));
create policy task_items_insert on public.task_items for
insert with check (public.can_edit_workspace(workspace_id));
create policy task_items_update on public.task_items for
update using (public.can_edit_workspace(workspace_id)) with check (public.can_edit_workspace(workspace_id));
create policy task_items_delete on public.task_items for delete using (public.can_edit_workspace(workspace_id));
-- Notes
create policy notes_select on public.notes for
select using (public.is_member(workspace_id));
create policy notes_insert on public.notes for
insert with check (public.can_edit_workspace(workspace_id));
create policy notes_update on public.notes for
update using (public.can_edit_workspace(workspace_id)) with check (public.can_edit_workspace(workspace_id));
create policy notes_delete on public.notes for delete using (public.can_edit_workspace(workspace_id));
-- Labels
create policy labels_select on public.labels for
select using (public.is_member(workspace_id));
create policy labels_insert on public.labels for
insert with check (public.can_edit_workspace(workspace_id));
create policy labels_update on public.labels for
update using (public.can_edit_workspace(workspace_id)) with check (public.can_edit_workspace(workspace_id));
create policy labels_delete on public.labels for delete using (public.can_edit_workspace(workspace_id));
-- Entity Labels
create policy entity_labels_select on public.entity_labels for
select using (public.is_member(workspace_id));
create policy entity_labels_insert on public.entity_labels for
insert with check (public.can_edit_workspace(workspace_id));
create policy entity_labels_delete on public.entity_labels for delete using (public.can_edit_workspace(workspace_id));
-- =============================================================================
-- 6. FINANCE POLICIES (STRICTLY PERSONAL — auth.uid() ONLY, ZERO workspace path)
-- =============================================================================
create policy wallets_own on public.wallets for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy finance_categories_own on public.finance_categories for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy transactions_own on public.transactions for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy budgets_own on public.budgets for all using (user_id = auth.uid()) with check (user_id = auth.uid());
-- =============================================================================
-- 7. DEVICE TOKENS, ACTIVITY LOG & THROTTLE POLICIES
-- =============================================================================
create policy device_tokens_own on public.device_tokens for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy activity_log_select on public.activity_log for
select using (public.is_member(workspace_id));
create policy activity_log_insert on public.activity_log for
insert with check (
    public.can_edit_workspace(workspace_id)
    and actor_id = auth.uid()
  );
-- task_notification_throttle has RLS enabled with NO client policies:
-- only service_role (Edge Function) can read/write it.
-- =============================================================================
-- 8. SECURE RPC FUNCTIONS FOR WORKSPACE COLLABORATION
-- =============================================================================
-- 8.1 Create a new Project Workspace atomically (inserts workspace + owner member)
create or replace function public.create_project_workspace(
    p_name text,
    p_color text default '#2F6FED'
  ) returns uuid language plpgsql security definer
set search_path = public as $$
declare v_uid uuid := auth.uid();
v_ws_id uuid := gen_random_uuid();
begin if v_uid is null then raise exception 'Unauthorized';
end if;
insert into public.workspaces (id, name, type, color, owner_id)
values (
    v_ws_id,
    trim(p_name),
    'project',
    coalesce(p_color, '#2F6FED'),
    v_uid
  );
insert into public.workspace_members (workspace_id, user_id, role)
values (v_ws_id, v_uid, 'owner');
return v_ws_id;
end;
$$;
-- 8.2 Accept a workspace invite via token (validates expiry & email if specified)
create or replace function public.accept_workspace_invite(p_token text) returns uuid language plpgsql security definer
set search_path = public as $$
declare v_uid uuid := auth.uid();
v_user_email text;
v_invite record;
begin if v_uid is null then raise exception 'Unauthorized';
end if;
select email into v_user_email
from auth.users
where id = v_uid;
select * into v_invite
from public.workspace_invites
where token = p_token for
update;
if not found then raise exception 'Undangan tidak ditemukan.';
end if;
if v_invite.accepted_at is not null then raise exception 'Undangan sudah pernah digunakan.';
end if;
if v_invite.expires_at < now() then raise exception 'Undangan sudah kedaluwarsa.';
end if;
if v_invite.email is not null
and lower(v_invite.email) <> lower(coalesce(v_user_email, '')) then raise exception 'Undangan ini ditujukan untuk alamat email lain.';
end if;
insert into public.workspace_members (workspace_id, user_id, role)
values (v_invite.workspace_id, v_uid, v_invite.role) on conflict (workspace_id, user_id) do nothing;
update public.workspace_invites
set accepted_by = v_uid,
  accepted_at = now()
where id = v_invite.id;
return v_invite.workspace_id;
end;
$$;
-- 8.3 Transfer workspace ownership before leaving
create or replace function public.transfer_workspace_ownership(p_workspace_id uuid, p_new_owner_id uuid) returns void language plpgsql security definer
set search_path = public as $$
declare v_uid uuid := auth.uid();
begin if not public.is_workspace_owner(p_workspace_id) then raise exception 'Hanya Owner yang dapat memindahkan kepemilikan workspace.';
end if;
if not exists (
  select 1
  from public.workspace_members
  where workspace_id = p_workspace_id
    and user_id = p_new_owner_id
) then raise exception 'Calon Owner baru harus sudah menjadi anggota workspace.';
end if;
update public.workspaces
set owner_id = p_new_owner_id
where id = p_workspace_id
  and type = 'project';
update public.workspace_members
set role = 'owner'
where workspace_id = p_workspace_id
  and user_id = p_new_owner_id;
update public.workspace_members
set role = 'editor'
where workspace_id = p_workspace_id
  and user_id = v_uid
  and p_new_owner_id <> v_uid;
end;
$$;

grant execute on function
  public.is_member(uuid),
  public.can_edit_workspace(uuid),
  public.is_workspace_owner(uuid),
  public.create_project_workspace(text, text),
  public.accept_workspace_invite(text),
  public.transfer_workspace_ownership(uuid, uuid)
to authenticated;