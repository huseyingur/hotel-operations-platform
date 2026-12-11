-- Tests for shifts, operational day and shift windows. Always rolls back; passes when the output
-- contains "ROLLBACK_OK: 13 checks passed".
do $$
declare
  hA uuid; hB uuid; n int; passed int := 0; r tstzrange; u uuid;
  uMgr uuid := gen_random_uuid(); uStaff uuid := gen_random_uuid(); uBStaff uuid := gen_random_uuid();
  mMgr uuid; mStaff uuid; mBStaff uuid; rMgr uuid; rStaff uuid; rBStaff uuid;
  sA uuid; sB uuid; sC uuid; sD uuid; sM uuid; sBhotelB uuid;
begin
  foreach u in array array[uMgr,uStaff,uBStaff] loop
    insert into auth.users (id, instance_id, aud, role, email)
    values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u::text || '@test.local');
    insert into public.profiles (id, display_name) values (u, 'user ' || left(u::text, 4));
  end loop;
  hA := private.bootstrap_hotel('Hotel A', 'hotel-a');
  hB := private.bootstrap_hotel('Hotel B', 'hotel-b');
  select id into rMgr from public.roles where hotel_id = hA and key = 'manager';
  select id into rStaff from public.roles where hotel_id = hA and key = 'staff';
  select id into rBStaff from public.roles where hotel_id = hB and key = 'staff';
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uMgr, 'mgr.a') returning id into mMgr;
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uStaff, 'staff.a') returning id into mStaff;
  insert into public.hotel_members (hotel_id, user_id, username) values (hB, uBStaff, 'staff.b') returning id into mBStaff;
  insert into public.member_roles (hotel_id, member_id, role_id) values (hA, mMgr, rMgr), (hA, mStaff, rStaff), (hB, mBStaff, rBStaff);
  select id into sA from public.shift_definitions where hotel_id = hA and code = 'A';
  select id into sB from public.shift_definitions where hotel_id = hA and code = 'B';
  select id into sC from public.shift_definitions where hotel_id = hA and code = 'C';
  select id into sD from public.shift_definitions where hotel_id = hA and code = 'D';
  select id into sM from public.shift_definitions where hotel_id = hA and code = 'M';
  select id into sBhotelB from public.shift_definitions where hotel_id = hB and code = 'A';

  select count(*) into n from public.shift_definitions where hotel_id = hA; if n <> 7 then raise exception 'FAIL T1 seeded % shifts', n; end if;
  select count(*) into n from public.shift_definitions where hotel_id = hA and kind = 'core'; if n <> 3 then raise exception 'FAIL T1 core shifts %', n; end if; passed := passed + 1;

  perform set_config('request.jwt.claims', json_build_object('sub', uStaff, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';

  if private.business_date(hA, timestamptz '2026-12-11 07:59:00+02') <> date '2026-12-10' then raise exception 'FAIL T2a'; end if;
  if private.business_date(hA, timestamptz '2026-12-11 08:00:00+02') <> date '2026-12-11' then raise exception 'FAIL T2b'; end if;
  if private.business_date(hA, timestamptz '2026-12-12 00:30:00+02') <> date '2026-12-11' then raise exception 'FAIL T2c'; end if;
  passed := passed + 1;

  r := private.shift_window(sA, date '2026-12-11');
  if lower(r) <> timestamptz '2026-12-11 08:00:00+02' or upper(r) <> timestamptz '2026-12-11 16:00:00+02' then raise exception 'FAIL T3 A %', r; end if;
  r := private.shift_window(sB, date '2026-12-11');
  if lower(r) <> timestamptz '2026-12-11 16:00:00+02' or upper(r) <> timestamptz '2026-12-12 00:00:00+02' then raise exception 'FAIL T3 B %', r; end if;
  r := private.shift_window(sC, date '2026-12-11');
  if lower(r) <> timestamptz '2026-12-12 00:00:00+02' or upper(r) <> timestamptz '2026-12-12 08:00:00+02' then raise exception 'FAIL T3 C %', r; end if;
  r := private.shift_window(sM, date '2026-12-11');
  if lower(r) <> timestamptz '2026-12-11 18:00:00+02' or upper(r) <> timestamptz '2026-12-12 02:00:00+02' then raise exception 'FAIL T3 M %', r; end if;
  passed := passed + 1;

  select count(*) into n from public.shift_definitions; if n <> 7 then raise exception 'FAIL T4 staff sees % shifts', n; end if; passed := passed + 1;
  if private.shift_window(sBhotelB, date '2026-12-11') is not null then raise exception 'FAIL T5 window of other hotel'; end if;
  if private.business_date(hB, now()) is not null then raise exception 'FAIL T5 business_date of other hotel'; end if; passed := passed + 1;
  begin
    insert into public.shift_assignments (hotel_id, member_id, business_date, shift_id) values (hA, mStaff, date '2026-12-11', sA);
    raise exception 'FAIL T6 staff planned a shift';
  exception when insufficient_privilege then passed := passed + 1; end;
  update public.shift_definitions set end_time = '17:00' where id = sA;
  get diagnostics n = row_count; if n <> 0 then raise exception 'FAIL T7 staff changed a shift'; end if; passed := passed + 1;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uMgr, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.shift_assignments (hotel_id, member_id, business_date, shift_id) values (hA, mStaff, date '2026-12-11', sA);
  insert into public.shift_assignments (hotel_id, member_id, business_date, shift_id) values (hA, mStaff, date '2026-12-11', sD);
  select count(*) into n from public.shift_assignments where member_id = mStaff and business_date = date '2026-12-11'; if n <> 2 then raise exception 'FAIL T8 combined shifts %', n; end if; passed := passed + 1;
  begin
    insert into public.shift_assignments (hotel_id, member_id, business_date, shift_id) values (hA, mStaff, date '2026-12-11', sA);
    raise exception 'FAIL T9 duplicate assignment accepted';
  exception when unique_violation then passed := passed + 1; end;
  begin
    insert into public.shift_assignments (hotel_id, member_id, business_date, shift_id) values (hA, mStaff, date '2026-12-12', sBhotelB);
    raise exception 'FAIL T10 cross-tenant shift accepted';
  exception when foreign_key_violation or insufficient_privilege then passed := passed + 1; end;
  update public.shift_definitions set end_time = '17:00' where id = sA;
  get diagnostics n = row_count; if n <> 1 then raise exception 'FAIL T11 manager cannot edit shift'; end if;
  select count(*) into n from public.audit_events where hotel_id = hA and table_name = 'shift_definitions' and action = 'UPDATE'; if n < 1 then raise exception 'FAIL T11 no audit'; end if; passed := passed + 1;
  delete from public.shift_assignments where member_id = mStaff and shift_id = sD;
  get diagnostics n = row_count; if n <> 1 then raise exception 'FAIL T12 manager cannot unassign'; end if; passed := passed + 1;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uBStaff, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.shift_assignments where hotel_id = hA; if n <> 0 then raise exception 'FAIL T13 hotel B sees hotel A plan'; end if;
  select count(*) into n from public.shift_definitions where hotel_id = hA; if n <> 0 then raise exception 'FAIL T13 hotel B sees hotel A shifts'; end if; passed := passed + 1;
  execute 'reset role';

  raise exception 'ROLLBACK_OK: % checks passed', passed;
end $$;
