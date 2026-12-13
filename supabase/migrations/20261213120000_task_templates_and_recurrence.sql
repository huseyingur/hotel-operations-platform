-- 0008 task templates and recurring tasks.
-- Templates describe a task; rules schedule it (daily / weekly / monthly). A generator inside the
-- database creates the tasks. One task per rule per business date is guaranteed by a unique index,
-- so running the generator twice (or catching up after downtime) never duplicates anything.

create table public.task_templates (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 200),
  description text check (description is null or length(description) <= 4000),
  category_id uuid,
  priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  department_id uuid,
  shift_id uuid,
  due_time time,
  active boolean not null default true,
  created_by uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (hotel_id, id),
  foreign key (hotel_id, category_id) references public.task_categories(hotel_id, id),
  foreign key (hotel_id, department_id) references public.departments(hotel_id, id),
  foreign key (hotel_id, shift_id) references public.shift_definitions(hotel_id, id)
);

create table public.task_template_items (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null,
  template_id uuid not null,
  label text not null check (length(btrim(label)) between 1 and 300),
  sort_order integer not null default 0,
  foreign key (hotel_id, template_id) references public.task_templates(hotel_id, id) on delete cascade
);
create index task_template_items_template on public.task_template_items (template_id, sort_order);

create table public.recurrence_rules (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  template_id uuid not null,
  frequency text not null check (frequency in ('daily','weekly','monthly')),
  weekdays smallint[] not null default '{}',
  month_day smallint check (month_day between 0 and 31),
  start_date date not null,
  end_date date,
  active boolean not null default true,
  created_by uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (hotel_id, id),
  foreign key (hotel_id, template_id) references public.task_templates(hotel_id, id),
  check (frequency <> 'weekly' or (cardinality(weekdays) > 0 and weekdays <@ array[1,2,3,4,5,6,7]::smallint[])),
  check (frequency <> 'monthly' or month_day is not null),
  check (end_date is null or end_date >= start_date)
);
create index recurrence_rules_active on public.recurrence_rules (hotel_id) where active;

alter table public.tasks
  add column template_id uuid,
  add column rule_id uuid,
  add foreign key (hotel_id, template_id) references public.task_templates(hotel_id, id),
  add foreign key (hotel_id, rule_id) references public.recurrence_rules(hotel_id, id);
create unique index tasks_one_per_rule_day on public.tasks (rule_id, business_date) where rule_id is not null;

create trigger audit_task_templates after insert or update or delete on public.task_templates for each row execute function private.audit_row();
create trigger audit_task_template_items after insert or update or delete on public.task_template_items for each row execute function private.audit_row();
create trigger audit_recurrence_rules after insert or update or delete on public.recurrence_rules for each row execute function private.audit_row();

-- ---------- internal helpers ----------
-- Business date without a membership check (the scheduler has no signed-in user).
create function private.hotel_business_date(h uuid, ts timestamptz) returns date
language sql stable security definer set search_path = '' as $$
  select ((ts at time zone hs.timezone) - hs.operational_day_start::interval)::date
  from public.hotel_settings hs where hs.hotel_id = h;
$$;
revoke all on function private.hotel_business_date(uuid, timestamptz) from public;

-- Does a schedule fire on this business date? Monthly day 0 = last day; 29-31 clamp to the last day.
create function private.rule_matches(p_freq text, p_weekdays smallint[], p_month_day smallint, d date) returns boolean
language sql immutable set search_path = '' as $$
  select case p_freq
    when 'daily' then true
    when 'weekly' then extract(isodow from d)::smallint = any (p_weekdays)
    when 'monthly' then extract(day from d)::int = least(
      case when p_month_day = 0 then 31 else p_month_day end,
      extract(day from (date_trunc('month', d) + interval '1 month - 1 day'))::int)
    else false
  end;
$$;
revoke all on function private.rule_matches(text, smallint[], smallint, date) from public;

-- Creates the task (and its checklist) for a business date. Returns null when it already exists.
create function private.instantiate_template(p_template uuid, p_date date, p_rule uuid, p_creator uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare t public.task_templates; hs public.hotel_settings; tid uuid; due timestamptz;
begin
  select * into t from public.task_templates where id = p_template;
  select * into hs from public.hotel_settings where hotel_id = t.hotel_id;
  due := case when t.due_time is null then null
              else ((p_date + (case when t.due_time < hs.operational_day_start then 1 else 0 end)) + t.due_time)
                   at time zone hs.timezone end;
  insert into public.tasks (hotel_id, title, description, category_id, priority, business_date,
                            shift_id, department_id, due_at, created_by, template_id, rule_id)
  values (t.hotel_id, t.title, t.description, t.category_id, t.priority, p_date,
          t.shift_id, t.department_id, due, p_creator, t.id, p_rule)
  on conflict (rule_id, business_date) where rule_id is not null do nothing
  returning id into tid;
  if tid is not null then
    insert into public.task_items (hotel_id, task_id, label, sort_order)
    select t.hotel_id, tid, i.label, i.sort_order from public.task_template_items i where i.template_id = t.id;
  end if;
  return tid;
end $$;
revoke all on function private.instantiate_template(uuid, date, uuid, uuid) from public;

-- Generator: for each active rule, creates the tasks of yesterday, today and tomorrow (business dates).
create function private.generate_recurring_tasks(p_hotel uuid default null, p_back int default 1, p_ahead int default 1)
returns int
language plpgsql security definer set search_path = '' as $$
declare r record; today date; d date; i int; created int := 0; tid uuid;
begin
  for r in
    select rr.id, rr.hotel_id, rr.template_id, rr.frequency, rr.weekdays, rr.month_day, rr.start_date, rr.end_date
    from public.recurrence_rules rr
    join public.task_templates tt on tt.id = rr.template_id and tt.hotel_id = rr.hotel_id
    where rr.active and tt.active and (p_hotel is null or rr.hotel_id = p_hotel)
  loop
    today := private.hotel_business_date(r.hotel_id, now());
    for i in 0 .. (p_back + p_ahead) loop
      d := today - p_back + i;
      if d >= r.start_date and (r.end_date is null or d <= r.end_date)
         and private.rule_matches(r.frequency, r.weekdays, r.month_day, d) then
        tid := private.instantiate_template(r.template_id, d, r.id, null);
        if tid is not null then created := created + 1; end if;
      end if;
    end loop;
  end loop;
  return created;
end $$;
revoke all on function private.generate_recurring_tasks(uuid, int, int) from public;

-- ---------- functions for managers ----------
create function public.create_task_template(
  p_hotel uuid, p_title text, p_description text default null, p_category uuid default null,
  p_priority text default 'normal', p_department uuid default null, p_shift uuid default null,
  p_due_time time default null, p_items text[] default '{}'
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare tid uuid; lbl text; i int := 0;
begin
  if not private.has_permission(p_hotel, 'checklists.manage') then raise exception 'forbidden' using errcode = '42501'; end if;
  insert into public.task_templates (hotel_id, title, description, category_id, priority, department_id, shift_id, due_time)
  values (p_hotel, btrim(p_title), nullif(btrim(coalesce(p_description, '')), ''), p_category, p_priority, p_department, p_shift, p_due_time)
  returning id into tid;
  foreach lbl in array coalesce(p_items, '{}') loop
    if btrim(lbl) <> '' then
      i := i + 1;
      insert into public.task_template_items (hotel_id, template_id, label, sort_order) values (p_hotel, tid, btrim(lbl), i);
    end if;
  end loop;
  return tid;
end $$;

create function public.update_task_template(
  p_template uuid, p_title text, p_description text default null, p_category uuid default null,
  p_priority text default 'normal', p_department uuid default null, p_shift uuid default null,
  p_due_time time default null, p_items text[] default '{}'
) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.task_templates; lbl text; i int := 0;
begin
  select * into t from public.task_templates where id = p_template for update;
  if not found or not private.has_permission(t.hotel_id, 'checklists.manage') then raise exception 'forbidden' using errcode = '42501'; end if;
  update public.task_templates
  set title = btrim(p_title), description = nullif(btrim(coalesce(p_description, '')), ''), category_id = p_category,
      priority = p_priority, department_id = p_department, shift_id = p_shift, due_time = p_due_time
  where id = p_template;
  delete from public.task_template_items where template_id = p_template;
  foreach lbl in array coalesce(p_items, '{}') loop
    if btrim(lbl) <> '' then
      i := i + 1;
      insert into public.task_template_items (hotel_id, template_id, label, sort_order) values (t.hotel_id, p_template, btrim(lbl), i);
    end if;
  end loop;
end $$;

create function public.set_template_active(p_template uuid, p_active boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.task_templates;
begin
  select * into t from public.task_templates where id = p_template for update;
  if not found or not private.has_permission(t.hotel_id, 'checklists.manage') then raise exception 'forbidden' using errcode = '42501'; end if;
  update public.task_templates set active = p_active where id = p_template;
end $$;

create function public.save_recurrence_rule(
  p_hotel uuid, p_template uuid, p_frequency text, p_weekdays smallint[] default '{}',
  p_month_day smallint default null, p_start date default null, p_end date default null, p_rule uuid default null
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare rid uuid; start_d date;
begin
  if not private.has_permission(p_hotel, 'checklists.manage') then raise exception 'forbidden' using errcode = '42501'; end if;
  start_d := coalesce(p_start, private.hotel_business_date(p_hotel, now()));
  if p_rule is null then
    insert into public.recurrence_rules (hotel_id, template_id, frequency, weekdays, month_day, start_date, end_date)
    values (p_hotel, p_template, p_frequency, coalesce(p_weekdays, '{}'), p_month_day, start_d, p_end)
    returning id into rid;
  else
    update public.recurrence_rules
    set template_id = p_template, frequency = p_frequency, weekdays = coalesce(p_weekdays, '{}'),
        month_day = p_month_day, start_date = start_d, end_date = p_end
    where id = p_rule and hotel_id = p_hotel
    returning id into rid;
    if rid is null then raise exception 'forbidden' using errcode = '42501'; end if;
  end if;
  perform private.generate_recurring_tasks(p_hotel);
  return rid;
end $$;

create function public.set_rule_active(p_rule uuid, p_active boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.recurrence_rules;
begin
  select * into r from public.recurrence_rules where id = p_rule for update;
  if not found or not private.has_permission(r.hotel_id, 'checklists.manage') then raise exception 'forbidden' using errcode = '42501'; end if;
  update public.recurrence_rules set active = p_active where id = p_rule;
  if p_active then perform private.generate_recurring_tasks(r.hotel_id); end if;
end $$;

-- One-off task from a template, optionally with assignees.
create function public.create_task_from_template(p_template uuid, p_assignees uuid[] default '{}', p_business_date date default null)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare t public.task_templates; tid uuid; m uuid;
begin
  select * into t from public.task_templates where id = p_template and active;
  if not found or not private.has_permission(t.hotel_id, 'tasks.create') then raise exception 'forbidden' using errcode = '42501'; end if;
  tid := private.instantiate_template(p_template, coalesce(p_business_date, private.business_date(t.hotel_id, now())), null, (select auth.uid()));
  foreach m in array coalesce(p_assignees, '{}') loop
    insert into public.task_assignees (hotel_id, task_id, member_id, assigned_by) values (t.hotel_id, tid, m, (select auth.uid()));
  end loop;
  return tid;
end $$;

revoke all on function
  public.create_task_template(uuid, text, text, uuid, text, uuid, uuid, time, text[]),
  public.update_task_template(uuid, text, text, uuid, text, uuid, uuid, time, text[]),
  public.set_template_active(uuid, boolean),
  public.save_recurrence_rule(uuid, uuid, text, smallint[], smallint, date, date, uuid),
  public.set_rule_active(uuid, boolean),
  public.create_task_from_template(uuid, uuid[], date)
  from public, anon;
grant execute on function
  public.create_task_template(uuid, text, text, uuid, text, uuid, uuid, time, text[]),
  public.update_task_template(uuid, text, text, uuid, text, uuid, uuid, time, text[]),
  public.set_template_active(uuid, boolean),
  public.save_recurrence_rule(uuid, uuid, text, smallint[], smallint, date, date, uuid),
  public.set_rule_active(uuid, boolean),
  public.create_task_from_template(uuid, uuid[], date)
  to authenticated;

-- ---------- RLS and grants (reads only; every write goes through the functions above) ----------
alter table public.task_templates enable row level security;
alter table public.task_template_items enable row level security;
alter table public.recurrence_rules enable row level security;

create policy templates_select on public.task_templates for select to authenticated
  using ((select private.has_permission(hotel_id, 'checklists.manage')) or (select private.has_permission(hotel_id, 'tasks.create')));
create policy template_items_select on public.task_template_items for select to authenticated
  using ((select private.has_permission(hotel_id, 'checklists.manage')) or (select private.has_permission(hotel_id, 'tasks.create')));
create policy rules_select on public.recurrence_rules for select to authenticated
  using ((select private.has_permission(hotel_id, 'checklists.manage')));

grant select on public.task_templates, public.task_template_items, public.recurrence_rules to authenticated;

-- ---------- scheduler: every 15 minutes, inside the database ----------
create extension if not exists pg_cron;
select cron.schedule('generate-recurring-tasks', '*/15 * * * *', $cron$select private.generate_recurring_tasks()$cron$);
