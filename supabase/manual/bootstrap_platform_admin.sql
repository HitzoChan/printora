-- MANUAL / REVIEWED ONLY — DO NOT RUN AUTOMATICALLY.
-- Purpose: bootstrap the first platform administrator after confirming the target
-- development project and the intended auth user ID.
--
-- Preconditions:
-- 1) Dedicated development Supabase project only (never production).
-- 2) Target auth user already exists and email is verified.
-- 3) Human reviewer confirms the UUID and reason.
-- 4) Run in a controlled SQL session (Supabase SQL editor / authorized CLI session).
-- 5) Do not expose service-role keys or DB passwords in chat or frontend code.
--
-- Replace placeholders before review/run:
--   <AUTH_USER_UUID>  -> auth.users.id / profiles.id of the intended admin
--   <GRANTED_BY_UUID> -> NULL for first bootstrap, or an existing admin profile id
--   <REASON>          -> short audited reason

begin;

insert into public.platform_admins (user_id, granted_by, reason)
values (
  '<AUTH_USER_UUID>'::uuid,
  null, -- first bootstrap only; otherwise use '<GRANTED_BY_UUID>'::uuid
  '<REASON>'
)
on conflict (user_id) do update
set revoked_at = null,
    granted_by = excluded.granted_by,
    reason = excluded.reason,
    granted_at = now();

-- Optional verification (review result before commit):
-- select user_id, granted_by, granted_at, revoked_at, reason
-- from public.platform_admins
-- where user_id = '<AUTH_USER_UUID>'::uuid;

commit;
