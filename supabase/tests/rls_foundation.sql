-- RLS tests for the foundation migration. Runs inside one transaction that always rolls back
-- (the final RAISE). CI passes only when the output contains "ROLLBACK_OK: 20 checks passed".
do $$
declare
  hA uuid; hB uuid;
  uAdmin uuid := gen_random_uuid(); uMgr uuid := gen_random_uuid(); uStaff uuid := gen_random_uuid(); uBAdmin uuid := gen_random_uuid();
  mAdmin uuid; mMgr uuid; mStaff uuid; mBAdmin uuid;
  rAdminA uuid; rDriverA uuid; rAdminB uuid; rStaffA uuid; rMgrA uuid;
  n int; passed int := 0;
  u uuid;
begin
  foreach u in array array[uAdmin,uMgr,uStaff,uBAdmin] loop
    insert into auth.users (id, instance_id, aud, role, email)
    values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u::text || '@test.local');
    insert into public.profiles (id, display_name) values (u, 'user ' || left(u::text, 4));
  end loop;
  hA := private.bootstrap_hotel('Hotel A', 'hotel-a');
  hB := private.bootstrap_hotel('Hotel B', 'hotel-b');
  select id into rAdminA from public.roles where hotel_id = hA and key = 'admin';
  select id into rMgrA from public.roles where hotel_id = hA and key = 'manager';
  select id into rStaffA from public.roles where hotel_id = hA and key = 'staff';
  select id into rDriverA from public.roles where hotel_id = hA and key = 'buggy_driver';
  select id into rAdminB from public.roles where hotel_id = hB and key = 'admin';
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uAdmin, 'admin.a') returning id into mAdmin;
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uMgr, 'mgr.a') returning id into mMgr;
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uStaff, 'staff.a') returning id into mStaff;
  insert into public.hotel_members (hotel_id, user_id, username) values (hB, uBAdmin, 'admin.b') returning id into mBAdmin;
  insert into public.member_roles (hotel_id, member_id, role_id) values (hA, mAdmin, rAdminA), (hA, mMgr, rMgrA), (hA, mStaff, rStaffA), (hB, mBAdmin, rAdminB);

  execute 'set local role anon';
  begin
    perform count(*) from public.hotels;
    raise exception 'FAIL T1 anon could read hotels';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uStaff, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.hotels; if n <> 1 then raise exception 'FAIL T2 staff sees % hotels', n; end if; passed := passed + 1;
  select count(*) into n from public.hotel_members where hotel_id = hB; if n <> 0 then raise exception 'FAIL T3 staff sees hotel B members'; end if;
  select count(*) into n from public.hotel_members where hotel_id = hA; if n <> 3 then raise exception 'FAIL T3 staff sees % hotel A members', n; end if; passed := passed + 1;
  begin
    insert into public.hotel_members (hotel_id, user_id, username) values (hA, uBAdmin, 'intruder');
    raise exception 'FAIL T4 staff inserted a member';
  exception when insufficient_privilege then passed := passed + 1; end;
  update public.hotel_settings set timezone = 'UTC' where hotel_id = hA;
  get diagnostics n = row_count; if n <> 0 then raise exception 'FAIL T5 staff changed settings'; end if; passed := passed + 1;
  select count(*) into n from public.audit_events; if n <> 0 then raise exception 'FAIL T6 staff read audit'; end if; passed := passed + 1;
  select count(*) into n from public.profiles where id = uBAdmin; if n <> 0 then raise exception 'FAIL T7 staff sees hotel B profile'; end if;
  select count(*) into n from public.profiles where id in (uAdmin, uStaff); if n <> 2 then raise exception 'FAIL T7 staff cannot see own hotel profiles'; end if; passed := passed + 1;
  update public.profiles set display_name = 'hacked' where id = uAdmin;
  get diagnostics n = row_count; if n <> 0 then raise exception 'FAIL T8 staff edited another profile'; end if;
  update public.profiles set display_name = 'my name' where id = uStaff;
  get diagnostics n = row_count; if n <> 1 then raise exception 'FAIL T8 staff cannot edit own profile'; end if; passed := passed + 1;
  begin
    insert into public.member_roles (hotel_id, member_id, role_id) values (hA, mStaff, rDriverA);
    raise exception 'FAIL T9 staff granted self a role';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uAdmin, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.audit_events where hotel_id = hA; if n = 0 then raise exception 'FAIL T10 admin sees no audit'; end if;
  select count(*) into n from public.audit_events where hotel_id = hB; if n <> 0 then raise exception 'FAIL T10 admin sees hotel B audit'; end if; passed := passed + 1;
  update public.hotel_settings set timezone = 'Europe/Istanbul' where hotel_id = hA;
  get diagnostics n = row_count; if n <> 1 then raise exception 'FAIL T11 admin cannot change settings'; end if;
  update public.hotel_settings set timezone = 'Europe/Istanbul' where hotel_id = hB;
  get diagnostics n = row_count; if n <> 0 then raise exception 'FAIL T11 admin changed hotel B settings'; end if; passed := passed + 1;
  begin
    update public.hotel_settings set timezone = 'Not/AZone' where hotel_id = hA;
    raise exception 'FAIL T12 invalid timezone accepted';
  exception when invalid_parameter_value then passed := passed + 1; end;
  begin
    insert into public.hotel_members (hotel_id, user_id, username) values (hB, uStaff, 'cross.tenant');
    raise exception 'FAIL T13 admin A added member to hotel B';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin
    insert into public.member_roles (hotel_id, member_id, role_id) values (hA, mStaff, rAdminB);
    raise exception 'FAIL T14 cross-tenant role link accepted';
  exception when foreign_key_violation or insufficient_privilege then passed := passed + 1; end;
  begin
    delete from public.audit_events;
    raise exception 'FAIL T15 audit delete allowed';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin
    update public.hotel_members set hotel_id = hB where id = mStaff;
    raise exception 'FAIL T16 member moved to another hotel';
  exception when insufficient_privilege then passed := passed + 1; end;
  delete from public.roles where hotel_id = hA and key = 'staff';
  get diagnostics n = row_count; if n <> 0 then raise exception 'FAIL T17 system role deleted'; end if; passed := passed + 1;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uMgr, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.member_roles (hotel_id, member_id, role_id) values (hA, mStaff, rDriverA);
  passed := passed + 1;
  begin
    insert into public.member_roles (hotel_id, member_id, role_id) values (hA, mStaff, rAdminA);
    raise exception 'FAIL T18 manager granted admin role';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  update public.hotel_members set status = 'inactive' where id = mStaff;
  perform set_config('request.jwt.claims', json_build_object('sub', uStaff, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.hotels; if n <> 0 then raise exception 'FAIL T19 inactive member still sees hotel'; end if; passed := passed + 1;
  execute 'reset role';

  raise exception 'ROLLBACK_OK: % checks passed', passed;
end $$;
