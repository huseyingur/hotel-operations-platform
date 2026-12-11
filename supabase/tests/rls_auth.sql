-- Tests for login throttling and my_permissions. Always rolls back; passes when the output
-- contains "ROLLBACK_OK: 11 checks passed".
do $$
declare
  hA uuid; hB uuid; n int; passed int := 0; i int; perms text[];
  uStaff uuid := gen_random_uuid(); uB uuid := gen_random_uuid(); u uuid;
  mStaff uuid; mB uuid; rStaff uuid; rB uuid;
begin
  foreach u in array array[uStaff,uB] loop
    insert into auth.users (id, instance_id, aud, role, email)
    values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u::text || '@test.local');
    insert into public.profiles (id, display_name) values (u, 'user ' || left(u::text, 4));
  end loop;
  hA := private.bootstrap_hotel('Hotel A', 'hotel-a-test');
  hB := private.bootstrap_hotel('Hotel B', 'hotel-b-test');
  select id into rStaff from public.roles where hotel_id = hA and key = 'staff';
  select id into rB from public.roles where hotel_id = hB and key = 'staff';
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uStaff, 'staff.a') returning id into mStaff;
  insert into public.hotel_members (hotel_id, user_id, username) values (hB, uB, 'staff.b') returning id into mB;
  insert into public.member_roles (hotel_id, member_id, role_id) values (hA, mStaff, rStaff), (hB, mB, rB);

  execute 'set local role anon';
  begin perform public.login_wait_seconds('x','y'); raise exception 'FAIL T1 anon throttle';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uStaff, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.login_record('x','y',false); raise exception 'FAIL T2 authenticated record';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin perform count(*) from public.auth_attempts; raise exception 'FAIL T3 attempts readable';
  exception when insufficient_privilege then passed := passed + 1; end;

  select array_agg(p) into perms from public.my_permissions(hA) p;
  if not ('fleet.request' = any(perms)) or 'people.manage' = any(perms) then raise exception 'FAIL T4 perms %', perms; end if;
  passed := passed + 1;
  select count(*) into n from public.my_permissions(hB); if n <> 0 then raise exception 'FAIL T5 other hotel perms'; end if;
  passed := passed + 1;
  execute 'reset role';
  execute 'set local role anon';
  begin perform public.my_permissions(hA); raise exception 'FAIL T6 anon perms';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  execute 'set local role service_role';
  for i in 1..4 loop perform public.login_record('hotel:bob', 'ip1', false); end loop;
  if public.login_wait_seconds('hotel:bob', 'ip1') <> 0 then raise exception 'FAIL T7 delayed too early'; end if;
  passed := passed + 1;
  perform public.login_record('hotel:bob', 'ip1', false);
  n := public.login_wait_seconds('hotel:bob', 'ip1');
  if n < 1 or n > 15 then raise exception 'FAIL T8 wait after 5 failures = %', n; end if;
  passed := passed + 1;
  if public.login_wait_seconds('hotel:alice', 'ip2') <> 0 then raise exception 'FAIL T9 other user delayed'; end if;
  passed := passed + 1;
  perform public.login_record('hotel:bob', 'ip1', true);
  if public.login_wait_seconds('hotel:bob', 'ip9') <> 0 then raise exception 'FAIL T10 success did not clear'; end if;
  passed := passed + 1;
  for i in 1..30 loop perform public.login_record('hotel:user' || i, 'ipX', false); end loop;
  if public.login_wait_seconds('hotel:fresh', 'ipX') < 1 then raise exception 'FAIL T11 ip not throttled'; end if;
  passed := passed + 1;
  execute 'reset role';

  raise exception 'ROLLBACK_OK: % checks passed', passed;
end $$;
