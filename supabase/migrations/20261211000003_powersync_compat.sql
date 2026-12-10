-- =============================================================================
-- Migration 003: PowerSync Compatibility (Real `id` columns & denormalized member profiles)
-- Run this once in Supabase SQL Editor before deploying powersync/sync-rules.yaml
-- =============================================================================

-- 1. Add real `id` column to composite-PK tables for PowerSync sync
alter table public.workspace_members
  add column if not exists id uuid not null default gen_random_uuid(),
  add column if not exists display_name text,
  add column if not exists avatar_url text;

create unique index if not exists idx_workspace_members_id
  on public.workspace_members (id);

alter table public.entity_labels
  add column if not exists id uuid not null default gen_random_uuid();

create unique index if not exists idx_entity_labels_id
  on public.entity_labels (id);

-- 2. Backfill display_name & avatar_url for any existing workspace_members rows
update public.workspace_members wm
set display_name = p.display_name,
    avatar_url = p.avatar_url
from public.profiles p
where p.id = wm.user_id
  and wm.display_name is null;

-- 3. Trigger: auto-populate display_name & avatar_url when a member joins a workspace
create or replace function public.sync_member_profile_on_insert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  select display_name, avatar_url
  into new.display_name, new.avatar_url
  from public.profiles
  where id = new.user_id;
  return new;
end;
$$;

drop trigger if exists trg_workspace_members_sync_profile on public.workspace_members;
create trigger trg_workspace_members_sync_profile
  before insert on public.workspace_members
  for each row execute function public.sync_member_profile_on_insert();

-- 4. Trigger: propagate profile name/avatar changes to workspace_members for offline teammates
create or replace function public.propagate_profile_to_members()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.display_name is distinct from old.display_name
     or new.avatar_url is distinct from old.avatar_url then
    update public.workspace_members
    set display_name = new.display_name,
        avatar_url = new.avatar_url
    where user_id = new.id;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_profiles_propagate_to_members on public.profiles;
create trigger trg_profiles_propagate_to_members
  after update on public.profiles
  for each row execute function public.propagate_profile_to_members();
