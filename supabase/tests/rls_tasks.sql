-- Tests for tasks, assignment, checklist behaviour, cancellation, visibility and tenant isolation.
-- Always rolls back; passes when the output contains "ROLLBACK_OK: 24 checks passed".
do $$
declare
  hA uuid; hB uuid; n int; passed int := 0; u uuid; st text; cb uuid; reason text;
  uMgr uuid := gen_random_uuid(); uS1 uuid := gen_random_uuid(); uS2 uuid := gen_random_uuid();
  uS3 uuid := gen_random_uuid(); uBM uuid := gen_random_uuid();
  mMgr uuid; mS1 uuid; mS2 uuid; mS3 uuid; mBM uuid;
  rMgrA uuid; rStaffA uuid; rMgrB uuid;
  depR uuid; depB uuid; depBhotelB uuid; catOps uuid; catMgmt uuid;
  tR uuid; tAll uuid; tMgmt uuid; items uuid[];
begin
  foreach u in array array[uMgr,uS1,uS2,uS3,uBM] loop
    insert into auth.users (id, instance_id, aud, role, email)
    values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u::text || '@test.local');
    insert into public.profiles (id, display_name) values (u, 'user ' || left(u::text, 4));
  end loop;
  hA := private.bootstrap_hotel('Hotel A', 'hotel-a-t');
  hB := private.bootstrap_hotel('Hotel B', 'hotel-b-t');
  select id into rMgrA from public.roles where hotel_id = hA and key = 'manager';
  select id into rStaffA from public.roles where hotel_id = hA and key = 'staff';
  select id into rMgrB from public.roles where hotel_id = hB and key = 'manager';
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uMgr, 'mgr') returning id into mMgr;
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uS1, 's1') returning id into mS1;
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uS2, 's2') returning id into mS2;
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uS3, 's3') returning id into mS3;
  insert into public.hotel_members (hotel_id, user_id, username) values (hB, uBM, 'bm') returning id into mBM;
  insert into public.member_roles (hotel_id, member_id, role_id) values
    (hA, mMgr, rMgrA), (hA, mS1, rStaffA), (hA, mS2, rStaffA), (hA, mS3, rStaffA), (hB, mBM, rMgrB);
  insert into public.departments (hotel_id, key, name) values (hA, 'reception', 'Reception') returning id into depR;
  insert into public.departments (hotel_id, key, name) values (hA, 'bell', 'Bell') returning id into depB;
  insert into public.departments (hotel_id, key, name) values (hB, 'front', 'Front') returning id into depBhotelB;
  insert into public.member_departments (hotel_id, member_id, department_id) values (hA, mS1, depR), (hA, mS2, depB);
  select id into catOps from public.task_categories where hotel_id = hA and key = 'operations';
  select id into catMgmt from public.task_categories where hotel_id = hA and key = 'management';

  perform set_config('request.jwt.claims', json_build_object('sub', uS1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.tasks (hotel_id, title, business_date) values (hA, 'x', current_date);
    raise exception 'FAIL T1 direct insert';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin
    perform public.create_task(hA, 'x');
    raise exception 'FAIL T2 staff created task';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uMgr, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  tR := public.create_task(hA, 'Check lobby', null, catOps, 'normal', null, null, depR, null, '{}', array['item one','item two']);
  tAll := public.create_task(hA, 'Everyone task', null, catOps, 'high', null, null, null, null, '{}', '{}');
  tMgmt := public.create_task(hA, 'Management only', null, catMgmt, 'normal', null, null, depR, null, '{}', '{}');
  select count(*) into n from public.tasks where id in (tR, tAll, tMgmt); if n <> 3 then raise exception 'FAIL T3 manager sees %', n; end if;
  passed := passed + 1;
  begin
    perform public.create_task(hA, 'bad dept', null, null, 'normal', null, null, depBhotelB);
    raise exception 'FAIL T16 foreign department accepted';
  exception when foreign_key_violation then passed := passed + 1; end;
  select count(*) into n from public.audit_events where hotel_id = hA and table_name = 'tasks' and action = 'INSERT'; if n < 3 then raise exception 'FAIL T17 audit %', n; end if;
  passed := passed + 1;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uS1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.tasks where id in (tR, tAll); if n <> 2 then raise exception 'FAIL T4a s1 sees %', n; end if;
  select count(*) into n from public.tasks where id = tMgmt; if n <> 0 then raise exception 'FAIL T4b s1 sees management task'; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uS2, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.tasks where id in (tR, tMgmt); if n <> 0 then raise exception 'FAIL T4c s2 sees other department'; end if;
  select count(*) into n from public.tasks where id = tAll; if n <> 1 then raise exception 'FAIL T4d s2 misses open task'; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uBM, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.tasks; if n <> 0 then raise exception 'FAIL T4e other hotel sees tasks'; end if;
  begin
    perform public.complete_task(tAll);
    raise exception 'FAIL T13 cross-tenant complete';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';
  passed := passed + 1;

  perform set_config('request.jwt.claims', json_build_object('sub', uS1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.set_task_assignees(tMgmt, array[mS1]);
    raise exception 'FAIL T12a staff assigned';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uMgr, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.set_task_assignees(tMgmt, array[mBM]);
    raise exception 'FAIL T12b cross-tenant assignee accepted';
  exception when foreign_key_violation then passed := passed + 1; end;
  perform public.set_task_assignees(tMgmt, array[mS1]);
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uS1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.tasks where id = tMgmt; if n <> 1 then raise exception 'FAIL T5 assignee cannot see task'; end if;
  passed := passed + 1;

  begin
    perform public.complete_task(tR);
    raise exception 'FAIL T6 completed with open items';
  exception when check_violation then passed := passed + 1; end;
  select array_agg(id order by sort_order) into items from public.task_items where task_id = tR;
  perform public.set_task_item(items[1], true);
  select status into st from public.tasks where id = tR; if st <> 'open' then raise exception 'FAIL T7a done too early'; end if;
  perform public.set_task_item(items[2], true);
  select status, completed_by into st, cb from public.tasks where id = tR;
  if st <> 'done' or cb <> uS1 then raise exception 'FAIL T7 not auto-completed (% %)', st, cb; end if;
  passed := passed + 1;
  perform public.set_task_item(items[1], false);
  select status, completed_by into st, cb from public.tasks where id = tR;
  if st <> 'open' or cb is not null then raise exception 'FAIL T8 not reopened'; end if;
  passed := passed + 1;
  perform public.set_task_item(items[1], true);
  begin
    perform public.cancel_task(tR, 'because');
    raise exception 'FAIL T10a staff cancelled';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin
    update public.tasks set status = 'done' where id = tAll;
    raise exception 'FAIL T14 direct update';
  exception when insufficient_privilege then passed := passed + 1; end;
  insert into public.task_comments (hotel_id, task_id, body) values (hA, tR, 'looks fine');
  begin
    insert into public.task_comments (hotel_id, task_id, body, author) values (hA, tR, 'forged', uS3);
    raise exception 'FAIL T15a forged author';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uS2, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.complete_task(tR);
    raise exception 'FAIL T9 other department completed';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin
    insert into public.task_comments (hotel_id, task_id, body) values (hA, tR, 'sneaky');
    raise exception 'FAIL T15b invisible task comment';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uS3, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.complete_task(tAll);
  select status, completed_by into st, cb from public.tasks where id = tAll;
  if st <> 'done' or cb <> uS3 then raise exception 'FAIL T19 completion not stamped'; end if;
  passed := passed + 1;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uMgr, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.cancel_task(tMgmt, 'ab');
    raise exception 'FAIL T10b short reason';
  exception when check_violation then passed := passed + 1; end;
  perform public.cancel_task(tMgmt, 'duplicate entry');
  select status, cancelled_by, cancel_reason into st, cb, reason from public.tasks where id = tMgmt;
  if st <> 'cancelled' or cb <> uMgr or reason <> 'duplicate entry' then raise exception 'FAIL T10c cancel stamps'; end if;
  passed := passed + 1;
  begin
    perform public.cancel_task(tAll, 'already done');
    raise exception 'FAIL T18 cancelled a done task';
  exception when check_violation then passed := passed + 1; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uS1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.reopen_task(tMgmt);
    raise exception 'FAIL T11a staff reopened cancelled';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uMgr, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.reopen_task(tMgmt);
  select status, cancel_reason into st, reason from public.tasks where id = tMgmt;
  if st <> 'open' or reason is not null then raise exception 'FAIL T11b reopen'; end if;
  passed := passed + 1;
  execute 'reset role';

  raise exception 'ROLLBACK_OK: % checks passed', passed;
end $$;
