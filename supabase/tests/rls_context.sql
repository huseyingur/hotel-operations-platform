-- Tests for public.my_context. Always rolls back; passes when the output contains
-- "ROLLBACK_OK: 6 checks passed".
do $$
declare
  hA uuid; hB uuid; passed int := 0; ctx jsonb; u uuid;
  uS uuid := gen_random_uuid(); uO uuid := gen_random_uuid(); mS uuid; mO uuid; rS uuid; rO uuid;
begin
  foreach u in array array[uS, uO] loop
    insert into auth.users (id, instance_id, aud, role, email)
    values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u::text || '@test.local');
    insert into public.profiles (id, display_name) values (u, 'user ' || left(u::text, 4));
  end loop;
  hA := private.bootstrap_hotel('Hotel A', 'hotel-a-ctx');
  hB := private.bootstrap_hotel('Hotel B', 'hotel-b-ctx');
  select id into rS from public.roles where hotel_id = hA and key = 'staff';
  select id into rO from public.roles where hotel_id = hB and key = 'staff';
  insert into public.hotel_members (hotel_id, user_id, username) values (hA, uS, 'staff.a') returning id into mS;
  insert into public.hotel_members (hotel_id, user_id, username) values (hB, uO, 'staff.b') returning id into mO;
  insert into public.member_roles (hotel_id, member_id, role_id) values (hA, mS, rS), (hB, mO, rO);
  insert into public.departments (hotel_id, key, name) values (hA, 'reception', 'Reception');

  execute 'set local role anon';
  begin perform public.my_context('hotel-a-ctx'); raise exception 'FAIL T1 anon';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uS, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  ctx := public.my_context('hotel-a-ctx');
  if ctx->'member'->'hotel'->>'slug' <> 'hotel-a-ctx' or ctx->'member'->>'username' <> 'staff.a' then raise exception 'FAIL T2 member %', ctx->'member'; end if;
  if ctx->'profile'->>'display_name' is null then raise exception 'FAIL T2 profile'; end if;
  passed := passed + 1;
  if not (ctx->'permissions' ? 'fleet.request') or (ctx->'permissions' ? 'people.manage') then raise exception 'FAIL T3 permissions %', ctx->'permissions'; end if;
  passed := passed + 1;
  if jsonb_array_length(ctx->'shifts') <> 7 or jsonb_array_length(ctx->'categories') <> 4 or jsonb_array_length(ctx->'departments') <> 1 then raise exception 'FAIL T4 lookups'; end if;
  if ctx->'settings'->>'timezone' <> 'Europe/Nicosia' or ctx->'settings'->>'day_start' not like '08:00%' then raise exception 'FAIL T4 settings %', ctx->'settings'; end if;
  passed := passed + 1;

  ctx := public.my_context('hotel-b-ctx');
  if ctx->'member' <> 'null'::jsonb or ctx->'permissions' <> '[]'::jsonb or ctx->'departments' <> '[]'::jsonb or ctx->'shifts' <> '[]'::jsonb or ctx->'settings' <> 'null'::jsonb then raise exception 'FAIL T5 leaked other hotel: %', ctx; end if;
  passed := passed + 1;
  execute 'reset role';

  update public.hotel_members set status = 'inactive' where id = mS;
  perform set_config('request.jwt.claims', json_build_object('sub', uS, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  ctx := public.my_context('hotel-a-ctx');
  if ctx->'member' <> 'null'::jsonb or ctx->'permissions' <> '[]'::jsonb then raise exception 'FAIL T6 inactive member still has context'; end if;
  passed := passed + 1;
  execute 'reset role';

  raise exception 'ROLLBACK_OK: % checks passed', passed;
end $$;
