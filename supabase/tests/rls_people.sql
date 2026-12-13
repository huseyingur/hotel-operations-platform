-- Tests for guarded member creation, status changes and admin protection.
-- Always rolls back; passes when the output contains "ROLLBACK_OK: 17 checks passed".
do $$
declare
  hA uuid; hB uuid; passed int := 0; u uuid; n int; mid uuid; got uuid;
  uAdmin uuid := gen_random_uuid(); uMgr uuid := gen_random_uuid(); uStaff uuid := gen_random_uuid();
  uNew1 uuid := gen_random_uuid(); uNew2 uuid := gen_random_uuid(); uNew3 uuid := gen_random_uuid(); uNew4 uuid := gen_random_uuid();
  mAdmin uuid; mMgr uuid; mStaff uuid;
  rAdmin uuid; rMgr uuid; rStaff uuid; rDriver uuid; rStaffB uuid; depA uuid;
begin
  foreach u in array array[uAdmin,uMgr,uStaff,uNew1,uNew2,uNew3,uNew4] loop
    insert into auth.users (id, instance_id, aud, role, email)
    values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u::text || '@test.local');
  end loop;
  insert into public.profiles (id, display_name) values (uAdmin,'admin'),(uMgr,'mgr'),(uStaff,'staff');
  hA := private.bootstrap_hotel('Hotel A', 'hotel-a-ppl');
  hB := private.bootstrap_hotel('Hotel B', 'hotel-b-ppl');
  select id into rAdmin from public.roles where hotel_id=hA and key='admin';
  select id into rMgr from public.roles where hotel_id=hA and key='manager';
  select id into rStaff from public.roles where hotel_id=hA and key='staff';
  select id into rDriver from public.roles where hotel_id=hA and key='buggy_driver';
  select id into rStaffB from public.roles where hotel_id=hB and key='staff';
  insert into public.departments (hotel_id,key,name) values (hA,'reception','Reception') returning id into depA;
  insert into public.hotel_members (hotel_id,user_id,username) values (hA,uAdmin,'adm') returning id into mAdmin;
  insert into public.hotel_members (hotel_id,user_id,username) values (hA,uMgr,'mgr') returning id into mMgr;
  insert into public.hotel_members (hotel_id,user_id,username) values (hA,uStaff,'stf') returning id into mStaff;
  insert into public.member_roles (hotel_id,member_id,role_id) values (hA,mAdmin,rAdmin),(hA,mMgr,rMgr),(hA,mStaff,rStaff);

  execute 'set local role anon';
  begin perform public.admin_can_manage_member(uMgr, mStaff); raise exception 'FAIL T1 anon';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uMgr, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.admin_create_member(uMgr, hA, uNew1, 'x1', 'X', array[rStaff], '{}'); raise exception 'FAIL T2 authenticated create';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin perform public.admin_set_member_status(uMgr, mStaff, false); raise exception 'FAIL T2b authenticated status';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  execute 'set local role service_role';
  begin perform public.admin_create_member(uStaff, hA, uNew1, 'x1', 'X', array[rStaff], '{}'); raise exception 'FAIL T3 staff created member';
  exception when insufficient_privilege then passed := passed + 1; end;
  mid := public.admin_create_member(uMgr, hA, uNew1, 'new.staff', ' New Staff ', array[rStaff, rDriver], array[depA]);
  begin perform public.admin_create_member(uMgr, hA, uNew2, 'sneaky.admin', 'S', array[rAdmin], '{}'); raise exception 'FAIL T5 manager created admin';
  exception when insufficient_privilege then passed := passed + 1; end;
  perform public.admin_create_member(uAdmin, hA, uNew2, 'second.admin', 'S', array[rAdmin], '{}');
  passed := passed + 1;
  begin perform public.admin_create_member(uMgr, hA, uNew3, 'cross', 'C', array[rStaffB], '{}'); raise exception 'FAIL T6 cross-tenant role';
  exception when foreign_key_violation then passed := passed + 1; end;
  begin perform public.admin_create_member(uMgr, hA, uNew4, 'new.staff', 'D', array[rStaff], '{}'); raise exception 'FAIL T7 duplicate username';
  exception when unique_violation then passed := passed + 1; end;
  if public.admin_can_manage_member(uMgr, mAdmin) then raise exception 'FAIL T8 manager may manage admin'; end if;
  if not public.admin_can_manage_member(uMgr, mStaff) then raise exception 'FAIL T8 manager may not manage staff'; end if;
  if not public.admin_can_manage_member(uAdmin, mAdmin) then raise exception 'FAIL T8 admin may not manage admin'; end if;
  if public.admin_can_manage_member(uStaff, mStaff) then raise exception 'FAIL T8 staff may manage'; end if;
  passed := passed + 1;
  got := public.admin_member_user(uMgr, mStaff); if got <> uStaff then raise exception 'FAIL T9 target user'; end if;
  begin perform public.admin_member_user(uMgr, mAdmin); raise exception 'FAIL T9b manager looked up admin';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin perform public.admin_set_member_status(uMgr, mMgr, false); raise exception 'FAIL T10 self deactivation';
  exception when check_violation then passed := passed + 1; end;
  begin perform public.admin_set_member_status(uMgr, mAdmin, false); raise exception 'FAIL T10b manager deactivated admin';
  exception when insufficient_privilege then passed := passed + 1; end;
  perform public.admin_set_member_status(uMgr, mStaff, false);
  execute 'reset role';

  select count(*) into n from public.member_roles where member_id = mid; if n <> 2 then raise exception 'FAIL T4 roles %', n; end if;
  select count(*) into n from public.member_departments where member_id = mid; if n <> 1 then raise exception 'FAIL T4 departments'; end if;
  if (select display_name from public.profiles where id = uNew1) <> 'New Staff' then raise exception 'FAIL T4 name not trimmed'; end if;
  passed := passed + 1;
  if (select status from public.hotel_members where id = mStaff) <> 'inactive' then raise exception 'FAIL T11 status not set'; end if;
  passed := passed + 1;
  select count(*) into n from public.audit_events where hotel_id = hA and table_name = 'hotel_members' and action = 'INSERT' and actor_user_id = uMgr;
  if n < 1 then raise exception 'FAIL T12 audit not attributed to the manager'; end if;
  select count(*) into n from public.audit_events where hotel_id = hA and table_name = 'hotel_members' and action = 'UPDATE' and actor_user_id = uMgr;
  if n < 1 then raise exception 'FAIL T12 status audit not attributed'; end if;
  passed := passed + 1;

  perform set_config('request.jwt.claims', json_build_object('sub', uMgr, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.hotel_members set status = 'inactive' where id = mAdmin;
  get diagnostics n = row_count; if n <> 0 then raise exception 'FAIL T13 manager deactivated admin directly'; end if;
  passed := passed + 1;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uAdmin, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.hotel_members set status = 'active' where id = mStaff;
  get diagnostics n = row_count; if n <> 1 then raise exception 'FAIL T14 admin cannot reactivate'; end if;
  passed := passed + 1;
  execute 'reset role';

  raise exception 'ROLLBACK_OK: % checks passed', passed;
end $$;
