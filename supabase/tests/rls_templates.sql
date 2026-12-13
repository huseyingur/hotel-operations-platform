-- Tests for templates, recurrence rules and the generator. Always rolls back; passes when the output
-- contains "ROLLBACK_OK: 14 checks passed".
do $$
declare
  hA uuid; hB uuid; passed int := 0; u uuid; n int; today date; dow2 smallint;
  uSup uuid := gen_random_uuid(); uS1 uuid := gen_random_uuid(); uS2 uuid := gen_random_uuid(); uBM uuid := gen_random_uuid();
  mSup uuid; mS1 uuid; mS2 uuid; mBM uuid; rSup uuid; rStaff uuid; rMgrB uuid;
  depA uuid; depB uuid; T uuid; T2 uuid; ruleDaily uuid; ruleWeekly uuid; ruleCatch uuid; ruleEnd uuid; ruleFuture uuid; ruleOther uuid;
  tid uuid; ts timestamptz;
begin
  foreach u in array array[uSup,uS1,uS2,uBM] loop
    insert into auth.users (id, instance_id, aud, role, email)
    values (u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u::text || '@test.local');
    insert into public.profiles (id, display_name) values (u, 'user ' || left(u::text, 4));
  end loop;
  hA := private.bootstrap_hotel('Hotel A', 'hotel-a-tpl');
  hB := private.bootstrap_hotel('Hotel B', 'hotel-b-tpl');
  select id into rSup from public.roles where hotel_id=hA and key='supervisor';
  select id into rStaff from public.roles where hotel_id=hA and key='staff';
  select id into rMgrB from public.roles where hotel_id=hB and key='manager';
  insert into public.departments (hotel_id,key,name) values (hA,'reception','Reception') returning id into depA;
  insert into public.departments (hotel_id,key,name) values (hA,'bell','Bell') returning id into depB;
  insert into public.hotel_members (hotel_id,user_id,username) values (hA,uSup,'sup') returning id into mSup;
  insert into public.hotel_members (hotel_id,user_id,username) values (hA,uS1,'s1') returning id into mS1;
  insert into public.hotel_members (hotel_id,user_id,username) values (hA,uS2,'s2') returning id into mS2;
  insert into public.hotel_members (hotel_id,user_id,username) values (hB,uBM,'bm') returning id into mBM;
  insert into public.member_roles (hotel_id,member_id,role_id) values (hA,mSup,rSup),(hA,mS1,rStaff),(hA,mS2,rStaff),(hB,mBM,rMgrB);
  insert into public.member_departments (hotel_id,member_id,department_id) values (hA,mS1,depA),(hA,mS2,depB);
  today := private.hotel_business_date(hA, now());

  if not private.rule_matches('monthly', '{}'::smallint[], 0::smallint, date '2027-02-28') or private.rule_matches('monthly', '{}'::smallint[], 0::smallint, date '2027-02-27') then raise exception 'FAIL T1a last day'; end if;
  if not private.rule_matches('monthly', '{}'::smallint[], 31::smallint, date '2027-04-30') then raise exception 'FAIL T1b clamp to 30'; end if;
  if not private.rule_matches('monthly', '{}'::smallint[], 15::smallint, date '2027-03-15') or private.rule_matches('monthly', '{}'::smallint[], 15::smallint, date '2027-03-16') then raise exception 'FAIL T1c day 15'; end if;
  if not private.rule_matches('weekly', array[1,3]::smallint[], null::smallint, date '2026-12-14') or private.rule_matches('weekly', array[1,3]::smallint[], null::smallint, date '2026-12-15') then raise exception 'FAIL T1d weekdays'; end if;
  passed := passed + 1;

  select count(*) into n from cron.job where jobname = 'generate-recurring-tasks'; if n <> 1 then raise exception 'FAIL T2 cron job'; end if;
  passed := passed + 1;

  perform set_config('request.jwt.claims', json_build_object('sub', uS1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.create_task_template(p_hotel => hA, p_title => 'x'); raise exception 'FAIL T3 staff created template';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin insert into public.task_templates (hotel_id, title) values (hA, 'x'); raise exception 'FAIL T4 direct insert';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uSup, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  T := public.create_task_template(p_hotel => hA, p_title => 'Lobby check', p_department => depA, p_due_time => time '09:30', p_items => array['first','second']);
  select count(*) into n from public.task_template_items where template_id = T; if n <> 2 then raise exception 'FAIL T5 items %', n; end if;
  begin perform public.save_recurrence_rule(p_hotel => hA, p_template => T, p_frequency => 'weekly'); raise exception 'FAIL T6 weekly without weekdays';
  exception when check_violation then passed := passed + 1; end;
  ruleDaily := public.save_recurrence_rule(p_hotel => hA, p_template => T, p_frequency => 'daily', p_start => today);
  execute 'reset role';
  select count(*) into n from public.tasks where rule_id = ruleDaily; if n <> 2 then raise exception 'FAIL T7 expected today+tomorrow, got %', n; end if;
  select count(*) into n from public.task_items ti join public.tasks t on t.id = ti.task_id where t.rule_id = ruleDaily; if n <> 4 then raise exception 'FAIL T7 items copied %', n; end if;
  select due_at into ts from public.tasks where rule_id = ruleDaily and business_date = today;
  if (ts at time zone 'Europe/Nicosia')::time <> time '09:30' then raise exception 'FAIL T7 due time %', ts; end if;
  passed := passed + 1;

  n := private.generate_recurring_tasks(hA); if n <> 0 then raise exception 'FAIL T8 created % on rerun', n; end if;
  n := private.generate_recurring_tasks(); if n <> 0 then raise exception 'FAIL T8 global rerun %', n; end if;
  select count(*) into n from public.tasks where rule_id = ruleDaily; if n <> 2 then raise exception 'FAIL T8 duplicates %', n; end if;
  passed := passed + 1;

  dow2 := (((extract(isodow from today)::int + 1) % 7) + 1)::smallint;
  perform set_config('request.jwt.claims', json_build_object('sub', uSup, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  ruleWeekly := public.save_recurrence_rule(p_hotel => hA, p_template => T, p_frequency => 'weekly', p_weekdays => array[dow2], p_start => today);
  ruleCatch := public.save_recurrence_rule(p_hotel => hA, p_template => T, p_frequency => 'daily', p_start => today - 1);
  ruleEnd := public.save_recurrence_rule(p_hotel => hA, p_template => T, p_frequency => 'daily', p_start => today - 3, p_end => today - 1);
  ruleFuture := public.save_recurrence_rule(p_hotel => hA, p_template => T, p_frequency => 'daily', p_start => today + 5);
  execute 'reset role';
  select count(*) into n from public.tasks where rule_id = ruleWeekly; if n <> 0 then raise exception 'FAIL T9 weekly fired on the wrong day (%)', n; end if;
  select count(*) into n from public.tasks where rule_id = ruleCatch; if n <> 3 then raise exception 'FAIL T10 catch-up %', n; end if;
  select count(*) into n from public.tasks where rule_id = ruleEnd; if n <> 1 then raise exception 'FAIL T11 end date %', n; end if;
  select count(*) into n from public.tasks where rule_id = ruleFuture; if n <> 0 then raise exception 'FAIL T12 future start %', n; end if;
  passed := passed + 1;

  perform set_config('request.jwt.claims', json_build_object('sub', uSup, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  T2 := public.create_task_template(p_hotel => hA, p_title => 'Second');
  ruleOther := public.save_recurrence_rule(p_hotel => hA, p_template => T2, p_frequency => 'daily', p_start => today);
  execute 'reset role';
  delete from public.task_items where task_id in (select id from public.tasks where template_id = T2);
  delete from public.tasks where template_id = T2;
  perform set_config('request.jwt.claims', json_build_object('sub', uSup, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.set_template_active(T2, false);
  execute 'reset role';
  perform private.generate_recurring_tasks(hA);
  select count(*) into n from public.tasks where template_id = T2; if n <> 0 then raise exception 'FAIL T13 inactive template generated %', n; end if;
  passed := passed + 1;

  perform set_config('request.jwt.claims', json_build_object('sub', uS1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.tasks where rule_id = ruleDaily; if n <> 2 then raise exception 'FAIL T14a dept member sees %', n; end if;
  select count(*) into n from public.task_templates; if n <> 0 then raise exception 'FAIL T14c staff read templates'; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uS2, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.tasks where rule_id = ruleDaily; if n <> 0 then raise exception 'FAIL T14b other dept sees %', n; end if;
  execute 'reset role';
  passed := passed + 1;

  perform set_config('request.jwt.claims', json_build_object('sub', uBM, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.update_task_template(T, 'hijack'); raise exception 'FAIL T15a update other hotel';
  exception when insufficient_privilege then passed := passed + 1; end;
  begin perform public.set_rule_active(ruleDaily, false); raise exception 'FAIL T15b rule other hotel';
  exception when insufficient_privilege then passed := passed + 1; end;
  select count(*) into n from public.task_templates; if n <> 0 then raise exception 'FAIL T15c reads other hotel templates'; end if;
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub', uS1, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin perform public.create_task_from_template(T); raise exception 'FAIL T16 staff used template';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', uSup, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  tid := public.create_task_from_template(T, array[mS1]);
  select count(*) into n from public.task_assignees where task_id = tid; if n <> 1 then raise exception 'FAIL T17 assignee'; end if;
  select count(*) into n from public.task_items where task_id = tid; if n <> 2 then raise exception 'FAIL T17 items'; end if;
  passed := passed + 1;
  execute 'reset role';

  raise exception 'ROLLBACK_OK: % checks passed', passed;
end $$;
