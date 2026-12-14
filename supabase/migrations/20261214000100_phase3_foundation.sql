-- Phase 3 foundation: schema, constraints, auth/profile bootstrap, RLS, and authorization helpers.
-- Scope: authentication/database foundation only. No reservation/upload workflow RPCs.
-- Safety: deny-by-default, no service-role usage in client, no broad authenticated grants.

begin;

create extension if not exists pgcrypto;
create extension if not exists btree_gist;

-- -----------------------------------------------------------------------------
-- Utility: updated_at trigger
-- -----------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

revoke all on function public.set_updated_at() from public;
revoke all on function public.set_updated_at() from anon;
revoke all on function public.set_updated_at() from authenticated;

-- -----------------------------------------------------------------------------
-- Profiles (application identity; no role column)
-- -----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(trim(display_name)) between 1 and 80),
  account_status text not null default 'active'
    check (account_status in ('active', 'suspended', 'deletion_pending', 'deleted')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;

revoke all on table public.profiles from anon;
revoke all on table public.profiles from authenticated;
grant select on table public.profiles to authenticated;

-- Profile bootstrap from auth.users (server-side only). Display name is sanitized;
-- never copy secrets. Public registration may be disabled at Auth config level.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  raw_name text;
  safe_name text;
begin
  raw_name := coalesce(new.raw_user_meta_data ->> 'display_name', '');
  safe_name := nullif(trim(raw_name), '');
  if safe_name is null then
    safe_name := 'User';
  end if;
  safe_name := left(safe_name, 80);

  insert into public.profiles (id, display_name)
  values (new.id, safe_name)
  on conflict (id) do nothing;

  return new;
end;
$$;

revoke all on function public.handle_new_user() from public;
revoke all on function public.handle_new_user() from anon;
revoke all on function public.handle_new_user() from authenticated;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- -----------------------------------------------------------------------------
-- Platform admin separation (no client writes)
-- -----------------------------------------------------------------------------
create table if not exists public.platform_admins (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  granted_by uuid references public.profiles(id) on delete set null,
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  reason text not null check (char_length(trim(reason)) between 1 and 500)
);

alter table public.platform_admins enable row level security;

revoke all on table public.platform_admins from anon;
revoke all on table public.platform_admins from authenticated;

-- -----------------------------------------------------------------------------
-- Authorization helper functions (SECURITY DEFINER, pinned search_path)
-- -----------------------------------------------------------------------------
create or replace function public.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.platform_admins pa
    join public.profiles p on p.id = pa.user_id
    where pa.user_id = auth.uid()
      and pa.revoked_at is null
      and p.account_status = 'active'
  );
$$;

revoke all on function public.is_platform_admin() from public;
-- No authenticated EXECUTE grant: not needed by RLS policies or client calls.
-- Internal calls from SECURITY DEFINER functions run as owner.

create or replace function public.current_account_active()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.account_status = 'active'
  );
$$;

revoke all on function public.current_account_active() from public;
-- No authenticated EXECUTE grant: used internally by SECURITY DEFINER RPCs only.

-- -----------------------------------------------------------------------------
-- Shops
-- -----------------------------------------------------------------------------
create table if not exists public.shops (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9-]{3,60}$'),
  name text not null check (char_length(trim(name)) between 1 and 120),
  description text check (description is null or char_length(description) <= 2000),
  address_line text check (address_line is null or char_length(address_line) <= 200),
  city text check (city is null or char_length(city) <= 100),
  contact_email text check (contact_email is null or char_length(contact_email) <= 254),
  contact_phone text check (contact_phone is null or char_length(contact_phone) <= 40),
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'suspended', 'closed')),
  intake_status text not null default 'open'
    check (intake_status in ('open', 'paused', 'closed')),
  timezone text not null default 'Asia/Manila' check (char_length(timezone) between 1 and 64),
  color_multiplier numeric(3,2) not null default 2.00
    check (color_multiplier >= 1.00 and color_multiplier <= 5.00),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  approved_at timestamptz,
  approved_by uuid references public.profiles(id) on delete set null
);

create trigger shops_set_updated_at
before update on public.shops
for each row execute function public.set_updated_at();

alter table public.shops enable row level security;
revoke all on table public.shops from anon;
revoke all on table public.shops from authenticated;

-- Public-safe projection for approved shops only. Excludes contact details.
-- Uses definer view (default) so anon/authenticated can read only this safe projection
-- without base-table grants. The view exposes approved rows and safe columns only.
-- SECURITY REVIEW NOTE: this is an intentional definer-view RLS bypass on public.shops,
-- limited to approved rows and the explicit safe column list below. Do not add contact
-- or private columns. Do not grant public access to the base public.shops table.
create or replace view public.public_shops as
select
  s.id,
  s.slug,
  s.name,
  s.description,
  s.city,
  s.timezone,
  s.intake_status
from public.shops s
where s.status = 'approved';

revoke all on table public.public_shops from anon;
revoke all on table public.public_shops from authenticated;
grant select on table public.public_shops to anon;
grant select on table public.public_shops to authenticated;

-- -----------------------------------------------------------------------------
-- Shop members
-- -----------------------------------------------------------------------------
create table if not exists public.shop_members (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('owner', 'manager', 'staff')),
  status text not null default 'invited' check (status in ('invited', 'active', 'revoked')),
  invited_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (shop_id, user_id)
);

create unique index if not exists shop_members_one_active_owner_idx
  on public.shop_members (shop_id)
  where role = 'owner' and status = 'active';

create trigger shop_members_set_updated_at
before update on public.shop_members
for each row execute function public.set_updated_at();

alter table public.shop_members enable row level security;
revoke all on table public.shop_members from anon;
revoke all on table public.shop_members from authenticated;
grant select on table public.shop_members to authenticated;

create or replace function public.is_shop_member(target_shop_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.shop_members sm
    join public.profiles p on p.id = sm.user_id
    where sm.shop_id = target_shop_id
      and sm.user_id = auth.uid()
      and sm.status = 'active'
      and p.account_status = 'active'
  );
$$;

revoke all on function public.is_shop_member(uuid) from public;
-- EXECUTE granted to authenticated: required for RLS policy evaluation on authenticated-owned rows.
-- Low-risk boolean (no row data returned); UUID oracle risk accepted/documented.
grant execute on function public.is_shop_member(uuid) to authenticated;

create or replace function public.has_shop_role(target_shop_id uuid, allowed_roles text[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.shop_members sm
    join public.profiles p on p.id = sm.user_id
    where sm.shop_id = target_shop_id
      and sm.user_id = auth.uid()
      and sm.status = 'active'
      and p.account_status = 'active'
      and sm.role = any(allowed_roles)
  );
$$;

revoke all on function public.has_shop_role(uuid, text[]) from public;
-- EXECUTE granted to authenticated: required for RLS policy evaluation on authenticated-owned rows.
-- Low-risk boolean (no row data returned); UUID oracle risk accepted/documented.
grant execute on function public.has_shop_role(uuid, text[]) to authenticated;

-- -----------------------------------------------------------------------------
-- Shop hours
-- -----------------------------------------------------------------------------
create table if not exists public.shop_hours (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  day_of_week smallint not null check (day_of_week between 0 and 6),
  opens_at time not null,
  closes_at time not null,
  is_closed boolean not null default false,
  check (closes_at > opens_at),
  unique (shop_id, day_of_week, opens_at)
);

alter table public.shop_hours enable row level security;
revoke all on table public.shop_hours from anon;
revoke all on table public.shop_hours from authenticated;
grant select on table public.shop_hours to anon;
grant select on table public.shop_hours to authenticated;

-- -----------------------------------------------------------------------------
-- Capacity slots
-- -----------------------------------------------------------------------------
create table if not exists public.capacity_slots (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  max_workload_units integer not null check (max_workload_units > 0 and max_workload_units <= 100000),
  reserved_workload_units integer not null default 0
    check (reserved_workload_units >= 0 and reserved_workload_units <= max_workload_units),
  intake_status text not null default 'open' check (intake_status in ('open', 'paused', 'closed')),
  version integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at > starts_at),
  unique (shop_id, starts_at),
  unique (id, shop_id)
);

alter table public.capacity_slots
  add constraint capacity_slots_no_overlap
  exclude using gist (shop_id with =, tstzrange(starts_at, ends_at, '[)') with &&);

create index if not exists capacity_slots_shop_starts_idx on public.capacity_slots (shop_id, starts_at);
create index if not exists capacity_slots_shop_status_starts_idx on public.capacity_slots (shop_id, intake_status, starts_at);
create index if not exists capacity_slots_starts_idx on public.capacity_slots (starts_at);

create trigger capacity_slots_set_updated_at
before update on public.capacity_slots
for each row execute function public.set_updated_at();

alter table public.capacity_slots enable row level security;
revoke all on table public.capacity_slots from anon;
revoke all on table public.capacity_slots from authenticated;
grant select on table public.capacity_slots to anon;
grant select on table public.capacity_slots to authenticated;

-- -----------------------------------------------------------------------------
-- Reservations
-- -----------------------------------------------------------------------------
create table if not exists public.reservations (
  id uuid primary key default gen_random_uuid(),
  reference text not null unique,
  student_id uuid not null references public.profiles(id) on delete restrict,
  shop_id uuid not null references public.shops(id),
  slot_id uuid not null,
  status text not null default 'draft'
    check (status in (
      'draft','uploading','pending_scan','awaiting_capacity','ready_for_review',
      'accepted','rejected','queued','printing','ready_for_pickup','completed',
      'cancelled','expired','failed'
    )),
  page_count integer not null default 0 check (page_count >= 0 and page_count <= 100),
  copies smallint not null default 1 check (copies between 1 and 5),
  color_mode text not null default 'mono' check (color_mode in ('mono', 'color')),
  paper_size text not null default 'A4' check (paper_size in ('A4', 'Letter')),
  color_multiplier_snapshot numeric(3,2) not null default 2.00
    check (color_multiplier_snapshot >= 1.00 and color_multiplier_snapshot <= 5.00),
  workload_units integer not null default 0 check (workload_units >= 0 and workload_units <= 2500),
  options_snapshot jsonb not null default '{}'::jsonb,
  hold_expires_at timestamptz,
  submission_error text check (submission_error is null or char_length(submission_error) <= 200),
  rejection_reason text check (rejection_reason is null or char_length(rejection_reason) <= 500),
  cancellation_reason text check (cancellation_reason is null or char_length(cancellation_reason) <= 500),
  failure_reason text check (failure_reason is null or char_length(failure_reason) <= 500),
  accepted_at timestamptz,
  rejected_at timestamptz,
  cancelled_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint reservations_slot_shop_fkey
    foreign key (slot_id, shop_id) references public.capacity_slots(id, shop_id),
  constraint reservations_id_student_unique unique (id, student_id)
);

create index if not exists reservations_student_created_idx on public.reservations (student_id, created_at desc);
create index if not exists reservations_shop_status_created_idx on public.reservations (shop_id, status, created_at desc);
create index if not exists reservations_slot_idx on public.reservations (slot_id);
create index if not exists reservations_status_hold_expires_idx on public.reservations (status, hold_expires_at);

create trigger reservations_set_updated_at
before update on public.reservations
for each row execute function public.set_updated_at();

alter table public.reservations enable row level security;
revoke all on table public.reservations from anon;
revoke all on table public.reservations from authenticated;

-- -----------------------------------------------------------------------------
-- Reservation documents (metadata only; no storage bucket/workflow in Phase 3)
-- -----------------------------------------------------------------------------
create table if not exists public.reservation_documents (
  id uuid primary key default gen_random_uuid(),
  reservation_id uuid not null unique,
  uploader_id uuid not null references public.profiles(id) on delete restrict,
  constraint reservation_documents_reservation_fkey
    foreign key (reservation_id, uploader_id) references public.reservations(id, student_id) on delete cascade,
  bucket_id text not null default 'reservation-documents',
  object_key text not null unique,
  original_filename text check (original_filename is null or char_length(original_filename) between 1 and 120),
  declared_mime_type text check (declared_mime_type is null or char_length(declared_mime_type) <= 255),
  detected_mime_type text check (detected_mime_type is null or char_length(detected_mime_type) <= 255),
  size_bytes bigint not null check (size_bytes > 0 and size_bytes <= 10485760),
  sha256 text check (sha256 is null or sha256 ~ '^[a-f0-9]{64}$'),
  page_count integer check (page_count is null or (page_count > 0 and page_count <= 100)),
  upload_status text not null default 'pending_upload'
    check (upload_status in ('pending_upload', 'uploaded', 'validated', 'rejected', 'deleted')),
  scan_status text not null default 'not_started'
    check (scan_status in ('not_started', 'pending', 'scanning', 'clean', 'infected', 'failed', 'skipped')),
  scan_engine text check (scan_engine is null or char_length(scan_engine) <= 120),
  scanned_at timestamptz,
  retention_delete_after timestamptz not null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists reservation_documents_reservation_idx on public.reservation_documents (reservation_id);
create index if not exists reservation_documents_scan_status_created_idx on public.reservation_documents (scan_status, created_at);
create index if not exists reservation_documents_retention_delete_after_idx on public.reservation_documents (retention_delete_after);

create trigger reservation_documents_set_updated_at
before update on public.reservation_documents
for each row execute function public.set_updated_at();

alter table public.reservation_documents enable row level security;
revoke all on table public.reservation_documents from anon;
revoke all on table public.reservation_documents from authenticated;

-- -----------------------------------------------------------------------------
-- Reservation status history (append-only)
-- -----------------------------------------------------------------------------
create table if not exists public.reservation_status_history (
  id bigint generated always as identity primary key,
  reservation_id uuid not null references public.reservations(id) on delete cascade,
  from_status text,
  to_status text not null,
  actor_id uuid references public.profiles(id) on delete set null,
  actor_role text not null check (actor_role in ('student', 'shop_owner', 'shop_manager', 'shop_staff', 'admin', 'system')),
  reason text check (reason is null or char_length(reason) <= 500),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists reservation_status_history_reservation_created_idx
  on public.reservation_status_history (reservation_id, created_at);

alter table public.reservation_status_history enable row level security;
revoke all on table public.reservation_status_history from anon;
revoke all on table public.reservation_status_history from authenticated;

-- -----------------------------------------------------------------------------
-- Audit events (append-only, no sensitive content)
-- -----------------------------------------------------------------------------
create table if not exists public.audit_events (
  id bigint generated always as identity primary key,
  occurred_at timestamptz not null default now(),
  actor_id uuid references public.profiles(id) on delete set null,
  actor_role text not null check (actor_role in ('anonymous', 'student', 'shop_owner', 'shop_manager', 'shop_staff', 'admin', 'system')),
  action text not null check (char_length(action) between 1 and 120),
  target_type text not null check (char_length(target_type) between 1 and 120),
  target_id uuid,
  reservation_id uuid,
  document_id uuid,
  outcome text not null check (outcome in ('success', 'denied', 'error')),
  reason text check (reason is null or char_length(reason) <= 500),
  request_id text check (request_id is null or char_length(request_id) <= 120),
  ip_hash text check (ip_hash is null or char_length(ip_hash) <= 128),
  user_agent_family text check (user_agent_family is null or char_length(user_agent_family) <= 120),
  metadata jsonb not null default '{}'::jsonb
);

create index if not exists audit_events_occurred_idx on public.audit_events (occurred_at desc);
create index if not exists audit_events_actor_occurred_idx on public.audit_events (actor_id, occurred_at desc);
create index if not exists audit_events_action_occurred_idx on public.audit_events (action, occurred_at desc);
create index if not exists audit_events_target_idx on public.audit_events (target_type, target_id);
create index if not exists audit_events_reservation_idx on public.audit_events (reservation_id);
create index if not exists audit_events_document_idx on public.audit_events (document_id);

alter table public.audit_events enable row level security;
revoke all on table public.audit_events from anon;
revoke all on table public.audit_events from authenticated;

-- -----------------------------------------------------------------------------
-- Idempotency keys (server-only; no client access)
-- -----------------------------------------------------------------------------
create table if not exists public.idempotency_keys (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  idempotency_key text not null check (char_length(idempotency_key) between 8 and 128),
  request_hash text not null check (char_length(request_hash) between 16 and 256),
  reservation_id uuid references public.reservations(id),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '24 hours'),
  unique (user_id, idempotency_key)
);

create index if not exists idempotency_keys_expires_idx on public.idempotency_keys (expires_at);

alter table public.idempotency_keys enable row level security;
revoke all on table public.idempotency_keys from anon;
revoke all on table public.idempotency_keys from authenticated;

-- -----------------------------------------------------------------------------
-- Public shop visibility helpers (minimal booleans; no row data returned)
-- -----------------------------------------------------------------------------
create or replace function public.is_shop_publicly_approved(target_shop_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.shops s
    where s.id = target_shop_id
      and s.status = 'approved'
  );
$$;

revoke all on function public.is_shop_publicly_approved(uuid) from public;
grant execute on function public.is_shop_publicly_approved(uuid) to anon;
grant execute on function public.is_shop_publicly_approved(uuid) to authenticated;

create or replace function public.is_shop_publicly_bookable(target_shop_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.shops s
    where s.id = target_shop_id
      and s.status = 'approved'
      and s.intake_status = 'open'
  );
$$;

revoke all on function public.is_shop_publicly_bookable(uuid) from public;
grant execute on function public.is_shop_publicly_bookable(uuid) to anon;
grant execute on function public.is_shop_publicly_bookable(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- Helper functions for policies
-- -----------------------------------------------------------------------------
create or replace function public.is_reservation_owner(target_reservation_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.reservations r
    where r.id = target_reservation_id
      and r.student_id = auth.uid()
  );
$$;

revoke all on function public.is_reservation_owner(uuid) from public;
-- No authenticated EXECUTE grant: helper reserved for server-side/RPC use; avoids ID-oracle exposure.

create or replace function public.can_view_reservation(target_reservation_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.reservations r
    where r.id = target_reservation_id
      and (
        r.student_id = auth.uid()
        or public.is_shop_member(r.shop_id)
        or public.is_platform_admin()
      )
  );
$$;

revoke all on function public.can_view_reservation(uuid) from public;
-- No authenticated EXECUTE grant: helper reserved for server-side/RPC use; avoids ID-oracle exposure.

-- -----------------------------------------------------------------------------
-- Minimal profile RPC (no role/status escalation)
-- -----------------------------------------------------------------------------
create or replace function public.update_own_profile(new_display_name text)
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  safe_name text;
  updated_row public.profiles;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;

  if not public.current_account_active() then
    raise exception 'account_not_active';
  end if;

  safe_name := trim(coalesce(new_display_name, ''));
  if char_length(safe_name) < 1 or char_length(safe_name) > 80 then
    raise exception 'invalid_display_name';
  end if;

  update public.profiles
  set display_name = safe_name,
      updated_at = now()
  where id = auth.uid()
  returning * into updated_row;

  if updated_row.id is null then
    raise exception 'profile_not_found';
  end if;

  return updated_row;
end;
$$;

revoke all on function public.update_own_profile(text) from public;
grant execute on function public.update_own_profile(text) to authenticated;

-- -----------------------------------------------------------------------------
-- RLS policies (deny-by-default; explicit allows only)
-- -----------------------------------------------------------------------------

-- profiles: owner can read own row only.
drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own
on public.profiles
for select
to authenticated
using (id = auth.uid());

-- shops: active members can read their own shop (including non-approved onboarding states).
drop policy if exists shops_select_member on public.shops;
create policy shops_select_member
on public.shops
for select
to authenticated
using (public.is_shop_member(id));

-- shop_members: user can read own memberships; owner/manager can read memberships for their shop.
drop policy if exists shop_members_select_own on public.shop_members;
create policy shop_members_select_own
on public.shop_members
for select
to authenticated
using (user_id = auth.uid());

drop policy if exists shop_members_select_shop_manager on public.shop_members;
create policy shop_members_select_shop_manager
on public.shop_members
for select
to authenticated
using (public.has_shop_role(shop_id, array['owner', 'manager']));

-- shop_hours: public can read hours for approved shops; members can read their own shop hours.
drop policy if exists shop_hours_select_public_approved on public.shop_hours;
create policy shop_hours_select_public_approved
on public.shop_hours
for select
to anon, authenticated
using (public.is_shop_publicly_approved(shop_id));

drop policy if exists shop_hours_select_member on public.shop_hours;
create policy shop_hours_select_member
on public.shop_hours
for select
to authenticated
using (public.is_shop_member(shop_id));

-- capacity_slots: public can read open future slots for approved shops; members can read own shop slots.
drop policy if exists capacity_slots_select_public_approved on public.capacity_slots;
create policy capacity_slots_select_public_approved
on public.capacity_slots
for select
to anon, authenticated
using (
  starts_at > now()
  and intake_status = 'open'
  and public.is_shop_publicly_bookable(shop_id)
);

drop policy if exists capacity_slots_select_member on public.capacity_slots;
create policy capacity_slots_select_member
on public.capacity_slots
for select
to authenticated
using (public.is_shop_member(shop_id));

-- reservations: student reads own; active shop member reads shop reservations.
drop policy if exists reservations_select_owner on public.reservations;
create policy reservations_select_owner
on public.reservations
for select
to authenticated
using (student_id = auth.uid());

drop policy if exists reservations_select_shop_member on public.reservations;
create policy reservations_select_shop_member
on public.reservations
for select
to authenticated
using (public.is_shop_member(shop_id));

-- reservation_documents: owner reads own metadata; active shop member reads shop metadata.
-- File access is separately gated in later phases; no client writes.
drop policy if exists reservation_documents_select_owner on public.reservation_documents;
create policy reservation_documents_select_owner
on public.reservation_documents
for select
to authenticated
using (uploader_id = auth.uid());

drop policy if exists reservation_documents_select_shop_member on public.reservation_documents;
create policy reservation_documents_select_shop_member
on public.reservation_documents
for select
to authenticated
using (
  exists (
    select 1
    from public.reservations r
    where r.id = reservation_documents.reservation_id
      and public.is_shop_member(r.shop_id)
  )
);

-- reservation_status_history: owner reads own reservation history; shop member reads shop history.
drop policy if exists reservation_status_history_select_owner on public.reservation_status_history;
create policy reservation_status_history_select_owner
on public.reservation_status_history
for select
to authenticated
using (
  exists (
    select 1 from public.reservations r
    where r.id = reservation_status_history.reservation_id
      and r.student_id = auth.uid()
  )
);

drop policy if exists reservation_status_history_select_shop_member on public.reservation_status_history;
create policy reservation_status_history_select_shop_member
on public.reservation_status_history
for select
to authenticated
using (
  exists (
    select 1 from public.reservations r
    where r.id = reservation_status_history.reservation_id
      and public.is_shop_member(r.shop_id)
  )
);

-- No policies for platform_admins, audit_events, idempotency_keys: deny all client access.
-- No insert/update/delete policies for any table above: deny all direct client writes.

commit;









