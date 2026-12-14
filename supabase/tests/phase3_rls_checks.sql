-- Phase 3 RLS / authorization verification script (SYNTHETIC DATA ONLY).
-- DO NOT run against production. Do not run without explicit dev-project confirmation.
--
-- Environment: Supabase SQL editor (development project) or privileged psql session.
-- Runs entirely inside a transaction and ends with ROLLBACK (no persistent data).
--
-- Compatibility note:
-- - Fixture setup inserts minimal rows into auth.users/profiles. Supabase auth.users schemas
--   can vary by version; if your project requires additional columns, run in a compatible
--   dev environment and adjust only fixture columns (not assertions/policies) under review.
-- - This script assumes Supabase auth.uid() reads JWT claims from request.jwt.claims.sub.
--
-- What this script verifies (PASS/FAIL assertions):
-- - anonymous can read public_shops view but not base tables
-- - anonymous/authenticated can read approved shop hours and eligible future/open slots
-- - anonymous/authenticated cannot read non-approved shop hours/slots via public policies
-- - authenticated cross-user profile/reservation/document/history isolation
-- - cross-shop isolation for shop-member reads
-- - revoked/inactive membership denied
-- - self-promotion/profile escalation denied
-- - protected admin/audit/idempotency tables denied
-- - public_shops view exposes only the exact safe approved projection
-- - update_own_profile RPC restrictions (own row only, no status/role escalation path)
--
-- NOT automatically executed by the app/CI in this repo.

begin;

do $$
declare
  v_student_a uuid := '00000000-0000-0000-0000-0000000000a1';
  v_student_b uuid := '00000000-0000-0000-0000-0000000000b2';
  v_shop_a uuid := '00000000-0000-0000-0000-00000000a001';
  v_shop_b uuid := '00000000-0000-0000-0000-00000000b002';
  v_shop_pending uuid := '00000000-0000-0000-0000-00000000c003';
  v_slot_a uuid := '00000000-0000-0000-0000-0000000005a1';
  v_slot_b uuid := '00000000-0000-0000-0000-0000000005b2';
  v_slot_pending uuid := '00000000-0000-0000-0000-0000000005c3';
  v_slot_closed uuid := '00000000-0000-0000-0000-0000000005c4';
  v_res_a uuid := '00000000-0000-0000-0000-0000000001a1';
  v_res_b uuid := '00000000-0000-0000-0000-0000000001b2';
  v_doc_a uuid := '00000000-0000-0000-0000-00000000d0a1';
  v_doc_b uuid := '00000000-0000-0000-0000-00000000d0b2';
  v_count bigint;
  v_sqlstate text;
  v_err text;
  v_detail text;
begin
  -- ---------------------------------------------------------------------------
  -- Fixtures (privileged transaction context). Uses synthetic IDs only.
  -- ---------------------------------------------------------------------------
  insert into auth.users (
    id, instance_id, aud, role, email, encrypted_password,
    email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at
  )
  values
    (
      v_student_a, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
      'synthetic-a@example.test', 'not-a-real-password-hash', now(),
      '{"provider":"email","providers":["email"]}'::jsonb, '{"display_name":"Synthetic Student A"}'::jsonb,
      now(), now()
    ),
    (
      v_student_b, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
      'synthetic-b@example.test', 'not-a-real-password-hash', now(),
      '{"provider":"email","providers":["email"]}'::jsonb, '{"display_name":"Synthetic Student B"}'::jsonb,
      now(), now()
    )
  on conflict (id) do nothing;

  -- Profiles may be created by trigger; ensure deterministic names.
  insert into public.profiles (id, display_name)
  values (v_student_a, 'Synthetic Student A'), (v_student_b, 'Synthetic Student B')
  on conflict (id) do update set display_name = excluded.display_name;

  insert into public.shops (id, slug, name, status, intake_status)
  values
    (v_shop_a, 'synthetic-shop-a', 'Synthetic Shop A', 'approved', 'open'),
    (v_shop_b, 'synthetic-shop-b', 'Synthetic Shop B', 'approved', 'open'),
    (v_shop_pending, 'synthetic-shop-pending', 'Synthetic Shop Pending', 'pending', 'open')
  on conflict (id) do nothing;

  insert into public.shop_members (shop_id, user_id, role, status)
  values
    (v_shop_a, v_student_a, 'owner', 'active'),
    (v_shop_b, v_student_b, 'owner', 'active')
  on conflict (shop_id, user_id) do nothing;

  insert into public.shop_hours (shop_id, day_of_week, opens_at, closes_at, is_closed)
  values
    (v_shop_a, 1, '08:00', '17:00', false),
    (v_shop_pending, 1, '08:00', '17:00', false)
  on conflict do nothing;

  insert into public.capacity_slots (id, shop_id, starts_at, ends_at, max_workload_units, reserved_workload_units, intake_status)
  values
    (v_slot_a, v_shop_a, now() + interval '1 day', now() + interval '1 day 1 hour', 100, 0, 'open'),
    (v_slot_b, v_shop_b, now() + interval '1 day', now() + interval '1 day 1 hour', 100, 0, 'open'),
    (v_slot_pending, v_shop_pending, now() + interval '1 day', now() + interval '1 day 1 hour', 100, 0, 'open'),
    (v_slot_closed, v_shop_a, now() + interval '2 day', now() + interval '2 day 1 hour', 100, 0, 'closed')
  on conflict (id) do nothing;

  insert into public.reservations (id, reference, student_id, shop_id, slot_id, status)
  values
    (v_res_a, 'SYN-A1', v_student_a, v_shop_a, v_slot_a, 'draft'),
    (v_res_b, 'SYN-B2', v_student_b, v_shop_b, v_slot_b, 'draft'),
    ('00000000-0000-0000-0000-0000000001a3', 'SYN-A3', v_student_a, v_shop_a, v_slot_a, 'draft')
  on conflict (id) do nothing;

  insert into public.reservation_documents (id, reservation_id, uploader_id, object_key, size_bytes, retention_delete_after)
  values
    (v_doc_a, v_res_a, v_student_a, 'reservations/syn-a/syn-a.pdf', 1234, now() + interval '1 day'),
    (v_doc_b, v_res_b, v_student_b, 'reservations/syn-b/syn-b.pdf', 1234, now() + interval '1 day')
  on conflict (id) do nothing;

  -- Negative invariant: uploader_id must match reservation owner.
  begin
    insert into public.reservation_documents (reservation_id, uploader_id, object_key, size_bytes, retention_delete_after)
    values ('00000000-0000-0000-0000-0000000001a3', v_student_b, 'reservations/syn-a/mismatch.pdf', 1234, now() + interval '1 day');
    raise exception 'FAIL reservation_document_owner_mismatch_should_fail';
  exception
    when insufficient_privilege then
      raise exception 'FAIL reservation_document_owner_mismatch_should_fail with unexpected denial SQLSTATE=%', SQLSTATE;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL reservation_document_owner_mismatch_should_fail' then raise; end if;
      -- Expected: FK/constraint violation (23503) from composite owner-match FK.
      if v_sqlstate not in ('23503', '23514', '42501') then
        raise exception 'FAIL reservation_document_owner_mismatch_unexpected SQLSTATE=% MSG=%', v_sqlstate, v_err;
      end if;
  end;

  -- ---------------------------------------------------------------------------
  -- Anonymous checks
  -- ---------------------------------------------------------------------------
  set local role anon;
  select count(*) into v_count from public.public_shops where id in (v_shop_a, v_shop_pending);
  if v_count <> 1 then raise exception 'FAIL anon_public_shops_approved_only expected 1 got %', v_count; end if;

  select count(*) into v_count from public.shop_hours where shop_id in (v_shop_a, v_shop_pending);
  if v_count <> 1 then raise exception 'FAIL anon_shop_hours_approved_only expected 1 got %', v_count; end if;

  select count(*) into v_count from public.capacity_slots where id in (v_slot_a, v_slot_pending, v_slot_closed);
  if v_count <> 1 then raise exception 'FAIL anon_slots_public_open_future_approved_only expected 1 got %', v_count; end if;

  begin
    perform * from public.profiles;
    raise exception 'FAIL anon_profiles_should_be_denied';
  exception
    when insufficient_privilege then
      null; -- expected
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL anon_profiles_should_be_denied' then raise; end if;
      raise exception 'FAIL anon_profiles_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  begin
    perform * from public.reservations;
    raise exception 'FAIL anon_reservations_should_be_denied';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL anon_reservations_should_be_denied' then raise; end if;
      raise exception 'FAIL anon_reservations_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  begin
    perform * from public.audit_events;
    raise exception 'FAIL anon_audit_events_should_be_denied';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL anon_audit_events_should_be_denied' then raise; end if;
      raise exception 'FAIL anon_audit_events_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  begin
    perform public.update_own_profile('hacker');
    raise exception 'FAIL anon_update_own_profile_should_be_denied';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL anon_update_own_profile_should_be_denied' then raise; end if;
      raise exception 'FAIL anon_update_own_profile_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;
  reset role;

  -- ---------------------------------------------------------------------------
  -- Authenticated Student A checks
  -- ---------------------------------------------------------------------------
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', v_student_a::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_student_a::text, 'role', 'authenticated')::text, true);

  select count(*) into v_count from public.profiles;
  if v_count <> 1 then raise exception 'FAIL student_a_profiles_own_only expected 1 got %', v_count; end if;

  select count(*) into v_count from public.reservations where id = v_res_a;
  if v_count <> 1 then raise exception 'FAIL student_a_own_reservation_visible expected 1 got %', v_count; end if;

  select count(*) into v_count from public.reservations where id = v_res_b;
  if v_count <> 0 then raise exception 'FAIL student_a_other_reservation_hidden expected 0 got %', v_count; end if;

  select count(*) into v_count from public.reservation_documents where id = v_doc_a;
  if v_count <> 1 then raise exception 'FAIL student_a_own_document_visible expected 1 got %', v_count; end if;

  select count(*) into v_count from public.reservation_documents where id = v_doc_b;
  if v_count <> 0 then raise exception 'FAIL student_a_other_document_hidden expected 0 got %', v_count; end if;

  select count(*) into v_count from public.shop_hours where shop_id = v_shop_pending;
  if v_count <> 0 then raise exception 'FAIL auth_non_member_pending_shop_hours_hidden expected 0 got %', v_count; end if;

  select count(*) into v_count from public.capacity_slots where id = v_slot_pending;
  if v_count <> 0 then raise exception 'FAIL auth_non_member_pending_shop_slot_hidden expected 0 got %', v_count; end if;

  -- Self-promotion / protected table writes must fail.
  begin
    insert into public.platform_admins (user_id, reason) values (v_student_a, 'self');
    raise exception 'FAIL self_platform_admin_insert_should_fail';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL self_platform_admin_insert_should_fail' then raise; end if;
      raise exception 'FAIL self_platform_admin_insert_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  begin
    insert into public.shop_members (shop_id, user_id, role, status)
    values (v_shop_b, v_student_a, 'owner', 'active');
    raise exception 'FAIL self_shop_member_insert_should_fail';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL self_shop_member_insert_should_fail' then raise; end if;
      raise exception 'FAIL self_shop_member_insert_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  begin
    update public.profiles set account_status = 'suspended' where id = v_student_a;
    raise exception 'FAIL profile_status_self_update_should_fail';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL profile_status_self_update_should_fail' then raise; end if;
      raise exception 'FAIL profile_status_self_update_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  begin
    perform * from public.platform_admins;
    raise exception 'FAIL platform_admins_select_should_fail';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL platform_admins_select_should_fail' then raise; end if;
      raise exception 'FAIL platform_admins_select_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  begin
    perform * from public.audit_events;
    raise exception 'FAIL audit_events_select_should_fail';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL audit_events_select_should_fail' then raise; end if;
      raise exception 'FAIL audit_events_select_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  begin
    perform * from public.idempotency_keys;
    raise exception 'FAIL idempotency_keys_select_should_fail';
  exception
    when insufficient_privilege then
      null;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL idempotency_keys_select_should_fail' then raise; end if;
      raise exception 'FAIL idempotency_keys_select_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
  end;

  -- update_own_profile RPC restrictions.
  perform public.update_own_profile('Renamed A');
  select count(*) into v_count from public.profiles where id = v_student_a and display_name = 'Renamed A';
  if v_count <> 1 then raise exception 'FAIL update_own_profile_should_update_display_name'; end if;

  begin
    perform public.update_own_profile('   ');
    raise exception 'FAIL update_own_profile_blank_should_fail';
  exception
    when insufficient_privilege then
      raise exception 'FAIL update_own_profile_blank_unexpected_denial SQLSTATE=%', SQLSTATE;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL update_own_profile_blank_should_fail' then raise; end if;
      if v_sqlstate <> 'P0001' then
        raise exception 'FAIL update_own_profile_blank_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
      end if;
  end;
  reset role;

  -- ---------------------------------------------------------------------------
  -- Cross-shop / revoked-member checks
  -- ---------------------------------------------------------------------------
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', v_student_b::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_student_b::text, 'role', 'authenticated')::text, true);

  select count(*) into v_count from public.reservations where shop_id = v_shop_a;
  if v_count <> 0 then raise exception 'FAIL cross_shop_reservation_hidden expected 0 got %', v_count; end if;

  select count(*) into v_count from public.reservation_documents where id = v_doc_a;
  if v_count <> 0 then raise exception 'FAIL cross_shop_document_hidden expected 0 got %', v_count; end if;

  reset role;

  -- Revoke Student B and verify no shop-member access.
  update public.shop_members set status = 'revoked' where shop_id = v_shop_b and user_id = v_student_b;

  set local role authenticated;
  perform set_config('request.jwt.claim.sub', v_student_b::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_student_b::text, 'role', 'authenticated')::text, true);

  select count(*) into v_count from public.reservations where shop_id = v_shop_b;
  if v_count <> 0 then raise exception 'FAIL revoked_member_shop_reservation_denied expected 0 got %', v_count; end if;
  reset role;

  -- Suspended account cannot use profile RPC (fail closed).
  update public.profiles set account_status = 'suspended' where id = v_student_b;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', v_student_b::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_student_b::text, 'role', 'authenticated')::text, true);
  begin
    perform public.update_own_profile('Should Fail');
    raise exception 'FAIL suspended_profile_update_should_fail';
  exception
    when insufficient_privilege then
      raise exception 'FAIL suspended_profile_update_unexpected_denial SQLSTATE=%', SQLSTATE;
    when others then
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_err = message_text;
      if v_err = 'FAIL suspended_profile_update_should_fail' then raise; end if;
      if v_sqlstate <> 'P0001' then
        raise exception 'FAIL suspended_profile_update_unexpected_error SQLSTATE=% MSG=%', v_sqlstate, v_err;
      end if;
  end;
  reset role;

  -- ---------------------------------------------------------------------------
  -- public_shops view projection/filter checks (privileged catalog inspection)
  -- ---------------------------------------------------------------------------
  select count(*) into v_count
  from information_schema.columns
  where table_schema = 'public' and table_name = 'public_shops';
  if v_count <> 7 then raise exception 'FAIL public_shops_column_count expected 7 got %', v_count; end if;

  select count(*) into v_count
  from information_schema.columns
  where table_schema = 'public' and table_name = 'public_shops'
    and column_name in ('id', 'slug', 'name', 'description', 'city', 'timezone', 'intake_status');
  if v_count <> 7 then raise exception 'FAIL public_shops_column_allowlist_mismatch expected 7 got %', v_count; end if;

  select count(*) into v_count
  from information_schema.columns
  where table_schema = 'public' and table_name = 'public_shops'
    and column_name not in ('id', 'slug', 'name', 'description', 'city', 'timezone', 'intake_status');
  if v_count <> 0 then raise exception 'FAIL public_shops_unexpected_columns expected 0 got %', v_count; end if;

  select count(*) into v_count from public.public_shops where id = v_shop_pending;
  if v_count <> 0 then raise exception 'FAIL public_shops_filters_non_approved expected 0 got %', v_count; end if;

  raise notice 'PASS: Phase 3 RLS verification assertions completed (transaction will roll back).';
end $$;

rollback;


