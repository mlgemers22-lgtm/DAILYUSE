-- =============================================================================
-- Migration 001: Initial Schema, Indexes, Triggers & Onboarding Automation
-- Project: DailyUse (Aplikasi Produktivitas & Keuangan Harian)
-- Stack: Supabase (PostgreSQL) + PowerSync
-- =============================================================================

-- Enable required extensions
create extension if not exists "pgcrypto";

-- =============================================================================
-- 1. CORE TABLES
-- =============================================================================

-- 1.1 Profiles (linked 1:1 with auth.users)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  avatar_url text,
  timezone text not null default 'Asia/Makassar',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 1.2 Workspaces (Personal & Project)
create table if not exists public.workspaces (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  type text not null check (type in ('personal', 'project')),
  color text not null default '#2F6FED',
  owner_id uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- 1.3 Workspace Members
create table if not exists public.workspace_members (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('owner', 'editor', 'viewer')),
  joined_at timestamptz not null default now(),
  primary key (workspace_id, user_id)
);

-- 1.4 Workspace Invites (7-day token link or email invite)
create table if not exists public.workspace_invites (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  token text not null unique,
  email text,
  role text not null default 'editor' check (role in ('editor', 'viewer')),
  invited_by uuid not null references public.profiles(id) on delete cascade,
  expires_at timestamptz not null default (now() + interval '7 days'),
  accepted_by uuid references public.profiles(id) on delete set null,
  accepted_at timestamptz,
  created_at timestamptz not null default now()
);

-- =============================================================================
-- 2. PRODUCTIVITY TABLES (Tasks, Sub-items, Notes, Labels)
-- =============================================================================

-- 2.1 Tasks (unified Task + Calendar Schedule Block entity)
create table if not exists public.tasks (
  id uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  title text not null,
  description text,
  status text not null default 'todo' check (status in ('todo', 'in_progress', 'done')),
  priority smallint not null default 1 check (priority in (0, 1, 2)), -- 0: Rendah, 1: Normal, 2: Tinggi
  assignee_id uuid references public.profiles(id) on delete set null,
  created_by uuid not null references public.profiles(id) on delete restrict,
  updated_by uuid references public.profiles(id) on delete set null,
  due_at timestamptz,
  start_at timestamptz,
  end_at timestamptz,
  all_day boolean not null default false,
  recurrence_rule text, -- e.g. FREQ=DAILY, FREQ=WEEKLY;BYDAY=MO,WE,FR, FREQ=MONTHLY;BYMONTHDAY=15
  recurrence_parent_id uuid references public.tasks(id) on delete set null,
  color text,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint tasks_time_range_valid check (end_at is null or start_at is null or end_at >= start_at)
);

-- 2.2 Task Sub-items (separate rows for conflict-free offline multi-user checklists)
-- Note: workspace_id is denormalized to enable direct PowerSync bucket partitioning without JOINs.
create table if not exists public.task_items (
  id uuid primary key,
  task_id uuid not null references public.tasks(id) on delete cascade,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  content text not null,
  is_done boolean not null default false,
  done_by uuid references public.profiles(id) on delete set null,
  position double precision not null default 0,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- 2.3 Notes
create table if not exists public.notes (
  id uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  title text,
  body text not null default '',
  is_pinned boolean not null default false,
  created_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- 2.4 Labels
create table if not exists public.labels (
  id uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  name text not null,
  color text not null,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- 2.5 Entity Labels (many-to-many for tasks & notes)
-- Note: workspace_id is denormalized for PowerSync bucket partitioning and fast RLS checks.
create table if not exists public.entity_labels (
  label_id uuid not null references public.labels(id) on delete cascade,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  entity_type text not null check (entity_type in ('task', 'note')),
  entity_id uuid not null,
  primary key (label_id, entity_type, entity_id)
);

-- =============================================================================
-- 3. FINANCE TABLES (Strictly Personal — locked to auth.uid(), NO workspace_id)
-- =============================================================================

-- 3.1 Wallets (Balance is ALWAYS calculated as initial_balance + sum(transactions))
create table if not exists public.wallets (
  id uuid primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  kind text not null default 'cash' check (kind in ('cash', 'bank', 'ewallet', 'other')),
  initial_balance bigint not null default 0, -- Integer IDR (no decimals)
  is_archived boolean not null default false,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- 3.2 Finance Categories
create table if not exists public.finance_categories (
  id uuid primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  kind text not null check (kind in ('income', 'expense')),
  icon text,
  color text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

-- 3.3 Transactions (Integer IDR, amount > 0)
create table if not exists public.transactions (
  id uuid primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null check (type in ('income', 'expense', 'transfer')),
  amount bigint not null check (amount > 0), -- Integer IDR
  wallet_id uuid not null references public.wallets(id) on delete restrict,
  to_wallet_id uuid references public.wallets(id) on delete restrict,
  category_id uuid references public.finance_categories(id) on delete set null,
  occurred_at timestamptz not null,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint transactions_transfer_valid check (
    (type = 'transfer' and to_wallet_id is not null and to_wallet_id <> wallet_id)
    or (type <> 'transfer')
  )
);

-- 3.4 Monthly Budgets per Category
create table if not exists public.budgets (
  id uuid primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  category_id uuid not null references public.finance_categories(id) on delete cascade,
  period_month date not null, -- Always stored as first day of month (YYYY-MM-01)
  amount bigint not null check (amount >= 0), -- Integer IDR
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint budgets_unique_active unique (user_id, category_id, period_month)
);

-- =============================================================================
-- 4. NOTIFICATIONS & AUDIT TABLES
-- =============================================================================

-- 4.1 Device Tokens (FCM Push Notifications)
create table if not exists public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  fcm_token text not null unique,
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now()
);

-- 4.2 Activity Log
create table if not exists public.activity_log (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  actor_id uuid not null references public.profiles(id) on delete cascade,
  entity_type text not null,
  entity_id uuid not null,
  action text not null,
  payload jsonb,
  created_at timestamptz not null default now()
);

-- 4.3 Task Notification Throttle (enforces max 1 team-update push per task per 10 mins)
create table if not exists public.task_notification_throttle (
  task_id uuid not null references public.tasks(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  notif_type text not null,
  last_sent_at timestamptz not null default now(),
  primary key (task_id, recipient_id, notif_type)
);

-- =============================================================================
-- 5. MANDATORY INDEXES (from PRD + Query Performance)
-- =============================================================================

-- PRD mandatory indexes
create index if not exists idx_tasks_workspace_start
  on public.tasks (workspace_id, start_at) where deleted_at is null;

create index if not exists idx_tasks_assignee_due
  on public.tasks (assignee_id, due_at) where deleted_at is null;

create index if not exists idx_task_items_task
  on public.task_items (task_id) where deleted_at is null;

create index if not exists idx_transactions_user_occurred_desc
  on public.transactions (user_id, occurred_at desc) where deleted_at is null;

create index if not exists idx_transactions_user_category_occurred
  on public.transactions (user_id, category_id, occurred_at) where deleted_at is null;

-- Additional indexes for RLS & PowerSync performance
create index if not exists idx_workspace_members_user
  on public.workspace_members (user_id);

create index if not exists idx_task_items_workspace
  on public.task_items (workspace_id);

create index if not exists idx_notes_workspace_pinned
  on public.notes (workspace_id, is_pinned desc, updated_at desc) where deleted_at is null;

create index if not exists idx_labels_workspace
  on public.labels (workspace_id) where deleted_at is null;

create index if not exists idx_entity_labels_workspace
  on public.entity_labels (workspace_id);

create index if not exists idx_wallets_user
  on public.wallets (user_id) where deleted_at is null;

create index if not exists idx_finance_categories_user
  on public.finance_categories (user_id, kind) where deleted_at is null;

create index if not exists idx_budgets_user_period
  on public.budgets (user_id, period_month) where deleted_at is null;

create index if not exists idx_device_tokens_user
  on public.device_tokens (user_id);

create index if not exists idx_workspace_invites_token
  on public.workspace_invites (token) where accepted_at is null;

-- =============================================================================
-- 6. TRIGGERS & BUSINESS RULE GUARDS
-- =============================================================================

-- 6.1 Generic updated_at trigger
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger trg_profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();
create trigger trg_workspaces_updated_at before update on public.workspaces
  for each row execute function public.set_updated_at();
create trigger trg_tasks_updated_at before update on public.tasks
  for each row execute function public.set_updated_at();
create trigger trg_task_items_updated_at before update on public.task_items
  for each row execute function public.set_updated_at();
create trigger trg_notes_updated_at before update on public.notes
  for each row execute function public.set_updated_at();
create trigger trg_labels_updated_at before update on public.labels
  for each row execute function public.set_updated_at();
create trigger trg_wallets_updated_at before update on public.wallets
  for each row execute function public.set_updated_at();
create trigger trg_finance_categories_updated_at before update on public.finance_categories
  for each row execute function public.set_updated_at();
create trigger trg_transactions_updated_at before update on public.transactions
  for each row execute function public.set_updated_at();
create trigger trg_budgets_updated_at before update on public.budgets
  for each row execute function public.set_updated_at();
create trigger trg_device_tokens_updated_at before update on public.device_tokens
  for each row execute function public.set_updated_at();

-- 6.2 Auto-populate workspace_id on task_items & entity_labels if omitted
create or replace function public.sync_task_item_workspace_id()
returns trigger
language plpgsql
as $$
begin
  if new.workspace_id is null then
    select workspace_id into new.workspace_id from public.tasks where id = new.task_id;
  end if;
  return new;
end;
$$;

create trigger trg_task_items_set_ws before insert on public.task_items
  for each row execute function public.sync_task_item_workspace_id();

create or replace function public.sync_entity_label_workspace_id()
returns trigger
language plpgsql
as $$
begin
  if new.workspace_id is null then
    select workspace_id into new.workspace_id from public.labels where id = new.label_id;
  end if;
  return new;
end;
$$;

create trigger trg_entity_labels_set_ws before insert on public.entity_labels
  for each row execute function public.sync_entity_label_workspace_id();

-- 6.3 Guard: Personal Workspace cannot be deleted (hard or soft)
create or replace function public.guard_personal_workspace()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'DELETE' and old.type = 'personal' then
    raise exception 'Personal Workspace tidak dapat dihapus.';
  end if;
  if tg_op = 'UPDATE' and old.type = 'personal' then
    if new.deleted_at is not null then
      raise exception 'Personal Workspace tidak dapat dihapus.';
    end if;
    if new.type <> 'personal' then
      raise exception 'Tipe Personal Workspace tidak dapat diubah.';
    end if;
  end if;
  return new;
end;
$$;

create trigger trg_guard_personal_workspace
  before update or delete on public.workspaces
  for each row execute function public.guard_personal_workspace();

-- 6.4 Guard: Personal Workspace cannot accept additional members & Owner must transfer before leaving
create or replace function public.guard_workspace_members()
returns trigger
language plpgsql
as $$
declare
  ws_type text;
  other_owners int;
begin
  if tg_op = 'INSERT' then
    select type into ws_type from public.workspaces where id = new.workspace_id;
    if ws_type = 'personal' then
      if exists (select 1 from public.workspace_members where workspace_id = new.workspace_id) then
        raise exception 'Personal Workspace tidak dapat menerima anggota lain.';
      end if;
    end if;
    return new;
  end if;

  if tg_op = 'DELETE' then
    if old.role = 'owner' then
      -- Allow deletion if workspace itself is being deleted
      if exists (select 1 from public.workspaces where id = old.workspace_id and deleted_at is null) then
        select count(*) into other_owners
        from public.workspace_members
        where workspace_id = old.workspace_id and role = 'owner' and user_id <> old.user_id;
        if other_owners = 0 then
          raise exception 'Owner wajib menunjuk Owner baru sebelum keluar dari workspace.';
        end if;
      end if;
    end if;
    return old;
  end if;

  return new;
end;
$$;

create trigger trg_guard_workspace_members
  before insert or delete on public.workspace_members
  for each row execute function public.guard_workspace_members();

-- 6.5 Auto-onboarding on new auth.users registration:
-- Creates Profile, Personal Workspace, Owner membership, Default Wallets (Cash, Bank, E-wallet),
-- and Default Finance Categories (Expense & Income) as specified in PRD.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_display_name text;
  v_ws_id uuid := gen_random_uuid();
begin
  v_display_name := coalesce(
    new.raw_user_meta_data->>'full_name',
    new.raw_user_meta_data->>'name',
    split_part(coalesce(new.email, 'Pengguna'), '@', 1)
  );

  -- 1. Create Profile
  insert into public.profiles (id, display_name, avatar_url)
  values (new.id, v_display_name, new.raw_user_meta_data->>'avatar_url')
  on conflict (id) do nothing;

  -- 2. Create Personal Workspace
  insert into public.workspaces (id, name, type, color, owner_id)
  values (v_ws_id, 'Personal', 'personal', '#2F6FED', new.id);

  -- 3. Add user as Owner
  insert into public.workspace_members (workspace_id, user_id, role)
  values (v_ws_id, new.id, 'owner');

  -- 4. Default Wallets: Cash, Bank, E-wallet
  insert into public.wallets (id, user_id, name, kind, initial_balance) values
    (gen_random_uuid(), new.id, 'Cash', 'cash', 0),
    (gen_random_uuid(), new.id, 'Bank', 'bank', 0),
    (gen_random_uuid(), new.id, 'E-wallet', 'ewallet', 0);

  -- 5. Default Expense Categories
  insert into public.finance_categories (id, user_id, name, kind, icon, color) values
    (gen_random_uuid(), new.id, 'Makan', 'expense', 'restaurant', '#F97316'),
    (gen_random_uuid(), new.id, 'Transport', 'expense', 'directions_car', '#3B82F6'),
    (gen_random_uuid(), new.id, 'Belanja', 'expense', 'shopping_bag', '#EC4899'),
    (gen_random_uuid(), new.id, 'Tagihan', 'expense', 'receipt_long', '#EF4444'),
    (gen_random_uuid(), new.id, 'Hiburan', 'expense', 'movie', '#8B5CF6'),
    (gen_random_uuid(), new.id, 'Kesehatan', 'expense', 'medical_services', '#10B981'),
    (gen_random_uuid(), new.id, 'Pendidikan', 'expense', 'school', '#06B6D4'),
    (gen_random_uuid(), new.id, 'Lainnya', 'expense', 'category', '#64748B');

  -- 6. Default Income Categories
  insert into public.finance_categories (id, user_id, name, kind, icon, color) values
    (gen_random_uuid(), new.id, 'Gaji', 'income', 'payments', '#22C55E'),
    (gen_random_uuid(), new.id, 'Freelance', 'income', 'work', '#14B8A6'),
    (gen_random_uuid(), new.id, 'Bonus', 'income', 'card_giftcard', '#EAB308'),
    (gen_random_uuid(), new.id, 'Lainnya', 'income', 'account_balance_wallet', '#64748B');

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- =============================================================================
-- 7. POWERSYNC LOGICAL REPLICATION PUBLICATION
-- =============================================================================
-- PowerSync requires a publication named `powersync` covering all synced tables.
drop publication if exists powersync;
create publication powersync for table
  public.profiles,
  public.workspaces,
  public.workspace_members,
  public.tasks,
  public.task_items,
  public.notes,
  public.labels,
  public.entity_labels,
  public.wallets,
  public.finance_categories,
  public.transactions,
  public.budgets;
