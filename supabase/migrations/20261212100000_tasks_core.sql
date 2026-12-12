-- 0004 tasks core: categories, tasks, assignees, checklist items, comments.
-- All state changes go through functions that check permission and stamp server-controlled
-- fields. API roles have no write grants on tasks, assignees or items.

create table public.task_categories (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  key text not null check (key ~ '^[a-z0-9_]{2,40}$'),
  name text not null check (length(btrim(name)) between 1 and 80),
  required_permission text references public.permissions(key),
  active boolean not null default true,
  sort_order integer not null default 0,
  unique (hotel_id, key),
  unique (hotel_id, id)
);

create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  title text not null check (length(btrim(title)) between 1 and 200),
  description text check (description is null or length(description) <= 4000),
  category_id uuid,
  priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  kind text not null default 'normal' check (kind in ('normal','cash_handover')),
  status text not null default 'open' check (status in ('open','done','cancelled')),
  business_date date not null,
  shift_id uuid,
  department_id uuid,
  due_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  completed_by uuid references public.profiles(id) on delete set null,
  completed_at timestamptz,
  cancelled_by uuid references public.profiles(id) on delete set null,
  cancelled_at timestamptz,
  cancel_reason text,
  unique (hotel_id, id),
  foreign key (hotel_id, category_id) references public.task_categories(hotel_id, id),
  foreign key (hotel_id, shift_id) references public.shift_definitions(hotel_id, id),
  foreign key (hotel_id, department_id) references public.departments(hotel_id, id),
  check ((status = 'done') = (completed_at is not null)),
  check ((status = 'cancelled') = (cancelled_at is not null)),
  check (status <> 'cancelled' or length(btrim(coalesce(cancel_reason, ''))) >= 3)
);
create index tasks_day_status on public.tasks (hotel_id, business_date, status);
create index tasks_open on public.tasks (hotel_id, due_at) where status = 'open';
create index tasks_department on public.tasks (department_id) where department_id is not null;

create table public.task_assignees (
  hotel_id uuid not null,
  task_id uuid not null,
  member_id uuid not null,
  assigned_at timestamptz not null default now(),
  assigned_by uuid references public.profiles(id) on delete set null,
  primary key (task_id, member_id),
  foreign key (hotel_id, task_id) references public.tasks(hotel_id, id) on delete cascade,
  foreign key (hotel_id, member_id) references public.hotel_members(hotel_id, id) on delete cascade
);
create index task_assignees_member on public.task_assignees (member_id);

create table public.task_items (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null,
  task_id uuid not null,
  label text not null check (length(btrim(label)) between 1 and 300),
  sort_order integer not null default 0,
  assigned_member_id uuid,
  done boolean not null default false,
  done_by uuid references public.profiles(id) on delete set null,
  done_at timestamptz,
  unique (hotel_id, id),
  foreign key (hotel_id, task_id) references public.tasks(hotel_id, id) on delete cascade,
  foreign key (hotel_id, assigned_member_id) references public.hotel_members(hotel_id, id),
  check (done = (done_at is not null))
);
create index task_items_task on public.task_items (task_id, sort_order);

create table public.task_comments (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null,
  task_id uuid not null,
  author uuid not null default auth.uid() references public.profiles(id),
  body text not null check (length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  foreign key (hotel_id, task_id) references public.tasks(hotel_id, id) on delete cascade
);
create index task_comments_task on public.task_comments (task_id, created_at);

-- Audit rows for tables keyed by two ids now include the task id too.
create or replace function private.audit_row() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  o jsonb; n jsonb; j jsonb; h uuid; rid text;
begin
  if tg_op in ('UPDATE','DELETE') then o := to_jsonb(old); end if;
  if tg_op in ('INSERT','UPDATE') then n := to_jsonb(new); end if;
  j := coalesce(n, o);
  h := coalesce((j->>'hotel_id')::uuid, case when tg_table_name = 'hotels' then (j->>'id')::uuid end);
  rid := coalesce(j->>'id',
                  nullif(concat_ws(':', j->>'task_id', j->>'role_id', j->>'permission_key', j->>'member_id', j->>'department_id'), ''),
                  j->>'hotel_id');
  insert into public.audit_events (hotel_id, actor_user_id, action, table_name, row_id, before, after)
  values (h, auth.uid(), tg_op, tg_table_name, rid, o, n);
  return null;
end $$;

create trigger audit_task_categories after insert or update or delete on public.task_categories for each row execute function private.audit_row();
create trigger audit_tasks after insert or update or delete on public.tasks for each row execute function private.audit_row();
create trigger audit_task_assignees after insert or update or delete on public.task_assignees for each row execute function private.audit_row();
create trigger audit_task_items after insert or update or delete on public.task_items for each row execute function private.audit_row();

-- ---------- helpers ----------
create function private.my_member_id(h uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select id from public.hotel_members
  where hotel_id = h and user_id = (select auth.uid()) and status = 'active';
$$;

-- A task is visible to: people with tasks.view_all, its creator, its assignees, and members of its
-- department (or everyone when it has no department) unless its category needs a permission they lack.
create function private.task_visible(p_task uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.tasks t
    where t.id = p_task
      and private.is_member(t.hotel_id)
      and (
        private.has_permission(t.hotel_id, 'tasks.view_all')
        or t.created_by = (select auth.uid())
        or exists (select 1 from public.task_assignees ta
                   where ta.task_id = t.id and ta.member_id = private.my_member_id(t.hotel_id))
        or (
          (t.category_id is null or not exists (
             select 1 from public.task_categories c
             where c.id = t.category_id and c.required_permission is not null
               and not private.has_permission(t.hotel_id, c.required_permission)))
          and (t.department_id is null or exists (
             select 1 from public.member_departments md
             where md.department_id = t.department_id and md.member_id = private.my_member_id(t.hotel_id)))
        )
      ));
$$;

revoke all on function private.my_member_id(uuid), private.task_visible(uuid) from public;
grant execute on function private.my_member_id(uuid), private.task_visible(uuid) to authenticated;

-- ---------- functions that change state ----------
create function public.create_task(
  p_hotel uuid, p_title text, p_description text default null, p_category uuid default null,
  p_priority text default 'normal', p_business_date date default null, p_shift uuid default null,
  p_department uuid default null, p_due_at timestamptz default null,
  p_assignees uuid[] default '{}', p_items text[] default '{}'
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare tid uuid; d date; m uuid; i int := 0; lbl text;
begin
  if not private.has_permission(p_hotel, 'tasks.create') then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  d := coalesce(p_business_date, private.business_date(p_hotel, now()));
  insert into public.tasks (hotel_id, title, description, category_id, priority, business_date,
                            shift_id, department_id, due_at, created_by)
  values (p_hotel, btrim(p_title), nullif(btrim(coalesce(p_description, '')), ''), p_category, p_priority,
          d, p_shift, p_department, p_due_at, (select auth.uid()))
  returning id into tid;
  foreach m in array coalesce(p_assignees, '{}') loop
    insert into public.task_assignees (hotel_id, task_id, member_id, assigned_by)
    values (p_hotel, tid, m, (select auth.uid()));
  end loop;
  foreach lbl in array coalesce(p_items, '{}') loop
    if btrim(lbl) <> '' then
      i := i + 1;
      insert into public.task_items (hotel_id, task_id, label, sort_order) values (p_hotel, tid, btrim(lbl), i);
    end if;
  end loop;
  return tid;
end $$;

create function public.set_task_assignees(p_task uuid, p_members uuid[]) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.tasks; m uuid;
begin
  select * into t from public.tasks where id = p_task for update;
  if not found or not private.has_permission(t.hotel_id, 'tasks.assign') then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if t.status <> 'open' then raise exception 'task is not open' using errcode = '23514'; end if;
  delete from public.task_assignees where task_id = p_task and member_id <> all (coalesce(p_members, '{}'));
  foreach m in array coalesce(p_members, '{}') loop
    insert into public.task_assignees (hotel_id, task_id, member_id, assigned_by)
    values (t.hotel_id, p_task, m, (select auth.uid()))
    on conflict do nothing;
  end loop;
end $$;

create function public.complete_task(p_task uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.tasks;
begin
  select * into t from public.tasks where id = p_task for update;
  if not found or not private.task_visible(p_task) then raise exception 'forbidden' using errcode = '42501'; end if;
  if t.status <> 'open' then raise exception 'task is not open' using errcode = '23514'; end if;
  if t.kind = 'cash_handover' then
    raise exception 'cash handover tasks are completed through the cash module' using errcode = '23514';
  end if;
  if exists (select 1 from public.task_items where task_id = p_task and not done) then
    raise exception 'all checklist items must be done first' using errcode = '23514';
  end if;
  update public.tasks set status = 'done', completed_by = (select auth.uid()), completed_at = now()
  where id = p_task;
end $$;

create function public.reopen_task(p_task uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.tasks;
begin
  select * into t from public.tasks where id = p_task for update;
  if not found or not private.task_visible(p_task) then raise exception 'forbidden' using errcode = '42501'; end if;
  if t.status = 'done' then
    if not (t.completed_by = (select auth.uid()) or private.has_permission(t.hotel_id, 'tasks.assign')) then
      raise exception 'forbidden' using errcode = '42501';
    end if;
    update public.tasks set status = 'open', completed_by = null, completed_at = null where id = p_task;
  elsif t.status = 'cancelled' then
    if not private.has_permission(t.hotel_id, 'tasks.cancel') then
      raise exception 'forbidden' using errcode = '42501';
    end if;
    update public.tasks set status = 'open', cancelled_by = null, cancelled_at = null, cancel_reason = null
    where id = p_task;
  else
    raise exception 'task is already open' using errcode = '23514';
  end if;
end $$;

create function public.cancel_task(p_task uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.tasks;
begin
  select * into t from public.tasks where id = p_task for update;
  if not found or not private.has_permission(t.hotel_id, 'tasks.cancel') then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if t.status <> 'open' then raise exception 'only open tasks can be cancelled' using errcode = '23514'; end if;
  if length(btrim(coalesce(p_reason, ''))) < 3 then
    raise exception 'a cancellation reason of at least 3 characters is required' using errcode = '23514';
  end if;
  update public.tasks
  set status = 'cancelled', cancelled_by = (select auth.uid()), cancelled_at = now(), cancel_reason = btrim(p_reason)
  where id = p_task;
end $$;

-- Ticking the last open item completes the task; un-ticking an item of a done task reopens it.
create function public.set_task_item(p_item uuid, p_done boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare it public.task_items; t public.tasks;
begin
  select * into it from public.task_items where id = p_item for update;
  if not found or not private.task_visible(it.task_id) then raise exception 'forbidden' using errcode = '42501'; end if;
  select * into t from public.tasks where id = it.task_id for update;
  if t.status = 'cancelled' then raise exception 'task is cancelled' using errcode = '23514'; end if;
  if it.done = p_done then return; end if;
  update public.task_items
  set done = p_done,
      done_by = case when p_done then (select auth.uid()) end,
      done_at = case when p_done then now() end
  where id = p_item;
  if p_done then
    if t.status = 'open' and t.kind = 'normal'
       and not exists (select 1 from public.task_items where task_id = t.id and not done) then
      update public.tasks set status = 'done', completed_by = (select auth.uid()), completed_at = now()
      where id = t.id;
    end if;
  elsif t.status = 'done' and t.kind = 'normal' then
    update public.tasks set status = 'open', completed_by = null, completed_at = null where id = t.id;
  end if;
end $$;

revoke all on function
  public.create_task(uuid, text, text, uuid, text, date, uuid, uuid, timestamptz, uuid[], text[]),
  public.set_task_assignees(uuid, uuid[]), public.complete_task(uuid), public.reopen_task(uuid),
  public.cancel_task(uuid, text), public.set_task_item(uuid, boolean)
  from public, anon;
grant execute on function
  public.create_task(uuid, text, text, uuid, text, date, uuid, uuid, timestamptz, uuid[], text[]),
  public.set_task_assignees(uuid, uuid[]), public.complete_task(uuid), public.reopen_task(uuid),
  public.cancel_task(uuid, text), public.set_task_item(uuid, boolean)
  to authenticated;

-- ---------- default categories, wired into the hotel bootstrap ----------
create function private.seed_default_categories(h uuid) returns void
language sql security definer set search_path = '' as $$
  insert into public.task_categories (hotel_id, key, name, required_permission, sort_order) values
    (h, 'operations', 'Operasyon', null, 1),
    (h, 'admin', 'İdari', null, 2),
    (h, 'management', 'Yönetim', 'tasks.view_all', 3),
    (h, 'checklist', 'Checklist', null, 4);
$$;
revoke all on function private.seed_default_categories(uuid) from public;

create or replace function private.bootstrap_hotel(p_name text, p_slug text,
  p_timezone text default 'Europe/Nicosia', p_locale text default 'tr') returns uuid
language plpgsql security definer set search_path = '' as $$
declare h uuid;
begin
  h := private.bootstrap_hotel_core(p_name, p_slug, p_timezone, p_locale);
  perform private.seed_default_shifts(h);
  perform private.seed_default_categories(h);
  return h;
end $$;

select private.seed_default_categories(h.id) from public.hotels h
where not exists (select 1 from public.task_categories c where c.hotel_id = h.id);

-- ---------- RLS and grants ----------
alter table public.task_categories enable row level security;
alter table public.tasks enable row level security;
alter table public.task_assignees enable row level security;
alter table public.task_items enable row level security;
alter table public.task_comments enable row level security;

create policy task_categories_select on public.task_categories for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy task_categories_insert on public.task_categories for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'settings.manage')));
create policy task_categories_update on public.task_categories for update to authenticated
  using ((select private.has_permission(hotel_id, 'settings.manage')))
  with check ((select private.has_permission(hotel_id, 'settings.manage')));

create policy tasks_select on public.tasks for select to authenticated
  using ((select private.task_visible(id)));
create policy task_assignees_select on public.task_assignees for select to authenticated
  using ((select private.task_visible(task_id)));
create policy task_items_select on public.task_items for select to authenticated
  using ((select private.task_visible(task_id)));
create policy task_comments_select on public.task_comments for select to authenticated
  using ((select private.task_visible(task_id)));
create policy task_comments_insert on public.task_comments for insert to authenticated
  with check (author = (select auth.uid()) and (select private.task_visible(task_id)));

grant select on public.task_categories, public.tasks, public.task_assignees,
  public.task_items, public.task_comments to authenticated;
grant insert (hotel_id, key, name, required_permission, sort_order) on public.task_categories to authenticated;
grant update (name, required_permission, active, sort_order) on public.task_categories to authenticated;
grant insert (hotel_id, task_id, body) on public.task_comments to authenticated;
