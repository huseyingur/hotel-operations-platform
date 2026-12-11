-- 0001 foundation: tenancy, identity, roles, permissions, audit, RLS.
-- Principles: default deny; no automatic grants to API roles; helper functions live in a
-- non-exposed schema; hotel_id on every business row with composite FKs so rows cannot
-- reference another tenant.

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke all on sequences from anon, authenticated;
alter default privileges in schema public revoke all on functions from anon, authenticated;

create table public.hotels (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 1 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$'),
  created_at timestamptz not null default now()
);

create table public.hotel_settings (
  hotel_id uuid primary key references public.hotels(id) on delete cascade,
  timezone text not null default 'Europe/Nicosia',
  default_locale text not null default 'tr' check (default_locale in ('tr','en')),
  currency text check (currency is null or currency ~ '^[A-Z]{3}$'),
  operational_day_start time not null default '08:00',
  branding jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (length(btrim(display_name)) between 1 and 120),
  locale text check (locale in ('tr','en')),
  created_at timestamptz not null default now()
);

create table public.permissions (
  key text primary key check (key ~ '^[a-z_]+\.[a-z_]+$'),
  description text not null
);

create table public.roles (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  key text not null check (key ~ '^[a-z0-9_]{2,40}$'),
  name text not null check (length(btrim(name)) between 1 and 80),
  is_system boolean not null default false,
  unique (hotel_id, key),
  unique (hotel_id, id)
);

create table public.role_permissions (
  hotel_id uuid not null,
  role_id uuid not null,
  permission_key text not null references public.permissions(key) on delete cascade,
  primary key (role_id, permission_key),
  foreign key (hotel_id, role_id) references public.roles(hotel_id, id) on delete cascade
);

create table public.hotel_members (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  username text not null check (username ~ '^[a-z0-9][a-z0-9._-]{1,38}$'),
  status text not null default 'active' check (status in ('active','inactive')),
  joined_at timestamptz not null default now(),
  unique (hotel_id, user_id),
  unique (hotel_id, username),
  unique (hotel_id, id)
);

create table public.member_roles (
  hotel_id uuid not null,
  member_id uuid not null,
  role_id uuid not null,
  primary key (member_id, role_id),
  foreign key (hotel_id, member_id) references public.hotel_members(hotel_id, id) on delete cascade,
  foreign key (hotel_id, role_id) references public.roles(hotel_id, id) on delete cascade
);

create table public.departments (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  key text not null check (key ~ '^[a-z0-9_]{2,40}$'),
  name text not null check (length(btrim(name)) between 1 and 80),
  active boolean not null default true,
  sort_order integer not null default 0,
  unique (hotel_id, key),
  unique (hotel_id, id)
);

create table public.member_departments (
  hotel_id uuid not null,
  member_id uuid not null,
  department_id uuid not null,
  primary key (member_id, department_id),
  foreign key (hotel_id, member_id) references public.hotel_members(hotel_id, id) on delete cascade,
  foreign key (hotel_id, department_id) references public.departments(hotel_id, id) on delete cascade
);

create table public.audit_events (
  id bigint generated always as identity primary key,
  hotel_id uuid not null references public.hotels(id),
  occurred_at timestamptz not null default now(),
  actor_user_id uuid,
  action text not null check (action in ('INSERT','UPDATE','DELETE')),
  table_name text not null,
  row_id text,
  before jsonb,
  after jsonb
);
create index audit_events_hotel_time on public.audit_events (hotel_id, occurred_at desc);
create index hotel_members_user on public.hotel_members (user_id) where status = 'active';

create function private.is_member(h uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.hotel_members m
    where m.hotel_id = h and m.user_id = (select auth.uid()) and m.status = 'active');
$$;

create function private.has_permission(h uuid, perm text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.hotel_members m
    join public.member_roles mr on mr.hotel_id = m.hotel_id and mr.member_id = m.id
    join public.role_permissions rp on rp.hotel_id = mr.hotel_id and rp.role_id = mr.role_id
    where m.hotel_id = h and m.user_id = (select auth.uid()) and m.status = 'active'
      and rp.permission_key = perm);
$$;

create function private.shares_hotel(u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.hotel_members a
    join public.hotel_members b on b.hotel_id = a.hotel_id
    where a.user_id = u and b.user_id = (select auth.uid()) and b.status = 'active');
$$;

create function private.is_admin_role(r uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.roles where id = r and key = 'admin');
$$;

revoke all on function private.is_member(uuid), private.has_permission(uuid, text),
  private.shares_hotel(uuid), private.is_admin_role(uuid) from public;
grant execute on function private.is_member(uuid), private.has_permission(uuid, text),
  private.shares_hotel(uuid), private.is_admin_role(uuid) to authenticated;

create function private.audit_row() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  o jsonb; n jsonb; j jsonb; h uuid; rid text;
begin
  if tg_op in ('UPDATE','DELETE') then o := to_jsonb(old); end if;
  if tg_op in ('INSERT','UPDATE') then n := to_jsonb(new); end if;
  j := coalesce(n, o);
  h := coalesce((j->>'hotel_id')::uuid, case when tg_table_name = 'hotels' then (j->>'id')::uuid end);
  rid := coalesce(j->>'id',
                  nullif(concat_ws(':', j->>'role_id', j->>'permission_key', j->>'member_id', j->>'department_id'), ''),
                  j->>'hotel_id');
  insert into public.audit_events (hotel_id, actor_user_id, action, table_name, row_id, before, after)
  values (h, auth.uid(), tg_op, tg_table_name, rid, o, n);
  return null;
end $$;

create function private.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;

create function private.check_timezone() returns trigger
language plpgsql set search_path = '' as $$
begin
  perform now() at time zone new.timezone;
  return new;
exception when others then
  raise exception 'invalid time zone: %', new.timezone using errcode = '22023';
end $$;

create trigger hotel_settings_touch before update on public.hotel_settings
  for each row execute function private.touch_updated_at();
create trigger hotel_settings_tz before insert or update on public.hotel_settings
  for each row execute function private.check_timezone();

create trigger audit_hotels after insert or update or delete on public.hotels for each row execute function private.audit_row();
create trigger audit_hotel_settings after insert or update or delete on public.hotel_settings for each row execute function private.audit_row();
create trigger audit_departments after insert or update or delete on public.departments for each row execute function private.audit_row();
create trigger audit_roles after insert or update or delete on public.roles for each row execute function private.audit_row();
create trigger audit_role_permissions after insert or update or delete on public.role_permissions for each row execute function private.audit_row();
create trigger audit_hotel_members after insert or update or delete on public.hotel_members for each row execute function private.audit_row();
create trigger audit_member_roles after insert or update or delete on public.member_roles for each row execute function private.audit_row();
create trigger audit_member_departments after insert or update or delete on public.member_departments for each row execute function private.audit_row();

insert into public.permissions (key, description) values
 ('people.manage','Manage members, departments and member roles (not the admin role)'),
 ('roles.manage','Create roles, change role permissions, assign the admin role'),
 ('settings.manage','Change hotel settings'),
 ('audit.view','Read the audit trail'),
 ('tasks.view_all','See all tasks regardless of audience'),
 ('tasks.create','Create tasks and templates'),
 ('tasks.assign','Assign tasks'),
 ('tasks.cancel','Cancel any task'),
 ('checklists.manage','Manage checklist templates'),
 ('shifts.manage','Manage shift plan and assignments'),
 ('handovers.manage','Manage handover items of all departments'),
 ('announcements.manage','Create and archive announcements'),
 ('reports.view','View management reports'),
 ('cash.handle','Take part in cash handovers'),
 ('cash.view','See all cash handovers and reports'),
 ('guest_data.view','See guest and reservation data'),
 ('fleet.request','Create buggy ride requests'),
 ('fleet.drive','Take a buggy, run trips, accept rides'),
 ('fleet.dispatch','Assign ride requests to drivers'),
 ('fleet.supervise','Close trips, handle incidents'),
 ('fleet.expenses','See and record fleet expenses'),
 ('fleet.admin','Manage buggies and stops'),
 ('courts.view','See court bookings'),
 ('courts.book','Create and cancel court bookings'),
 ('courts.manage','Manage courts, blocks and apartments');

create function private.bootstrap_hotel(p_name text, p_slug text,
  p_timezone text default 'Europe/Nicosia', p_locale text default 'tr') returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  h uuid; r_admin uuid; r_manager uuid; r_sup uuid; r_staff uuid; r_driver uuid;
begin
  insert into public.hotels (name, slug) values (p_name, p_slug) returning id into h;
  insert into public.hotel_settings (hotel_id, timezone, default_locale) values (h, p_timezone, p_locale);

  insert into public.roles (hotel_id, key, name, is_system) values (h,'admin','Admin',true) returning id into r_admin;
  insert into public.roles (hotel_id, key, name, is_system) values (h,'manager','Manager',true) returning id into r_manager;
  insert into public.roles (hotel_id, key, name, is_system) values (h,'supervisor','Supervisor',true) returning id into r_sup;
  insert into public.roles (hotel_id, key, name, is_system) values (h,'staff','Staff',true) returning id into r_staff;
  insert into public.roles (hotel_id, key, name, is_system) values (h,'buggy_driver','Buggy driver',true) returning id into r_driver;

  insert into public.role_permissions (hotel_id, role_id, permission_key)
    select h, r_admin, key from public.permissions;
  insert into public.role_permissions (hotel_id, role_id, permission_key)
    select h, r_manager, key from public.permissions where key <> 'roles.manage';
  insert into public.role_permissions (hotel_id, role_id, permission_key)
    select h, r_sup, key from public.permissions where key = any (array[
      'tasks.view_all','tasks.create','tasks.assign','tasks.cancel','checklists.manage','shifts.manage',
      'handovers.manage','announcements.manage','reports.view','cash.handle','cash.view','guest_data.view',
      'fleet.request','fleet.dispatch','fleet.supervise','courts.view','courts.book','courts.manage','audit.view']);
  insert into public.role_permissions (hotel_id, role_id, permission_key)
    select h, r_staff, key from public.permissions where key = any (array[
      'cash.handle','fleet.request','courts.view','courts.book']);
  insert into public.role_permissions (hotel_id, role_id, permission_key)
    select h, r_driver, key from public.permissions where key = any (array['fleet.drive']);
  return h;
end $$;
revoke all on function private.bootstrap_hotel(text, text, text, text) from public;

alter table public.hotels enable row level security;
alter table public.hotel_settings enable row level security;
alter table public.profiles enable row level security;
alter table public.permissions enable row level security;
alter table public.roles enable row level security;
alter table public.role_permissions enable row level security;
alter table public.hotel_members enable row level security;
alter table public.member_roles enable row level security;
alter table public.departments enable row level security;
alter table public.member_departments enable row level security;
alter table public.audit_events enable row level security;

create policy hotels_select on public.hotels for select to authenticated
  using ((select private.is_member(id)));

create policy settings_select on public.hotel_settings for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy settings_update on public.hotel_settings for update to authenticated
  using ((select private.has_permission(hotel_id, 'settings.manage')))
  with check ((select private.has_permission(hotel_id, 'settings.manage')));

create policy profiles_select on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.shares_hotel(id)));
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy permissions_select on public.permissions for select to authenticated using (true);

create policy roles_select on public.roles for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy roles_insert on public.roles for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'roles.manage')) and not is_system);
create policy roles_update on public.roles for update to authenticated
  using ((select private.has_permission(hotel_id, 'roles.manage')))
  with check ((select private.has_permission(hotel_id, 'roles.manage')));
create policy roles_delete on public.roles for delete to authenticated
  using ((select private.has_permission(hotel_id, 'roles.manage')) and not is_system);

create policy role_permissions_select on public.role_permissions for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy role_permissions_insert on public.role_permissions for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'roles.manage')));
create policy role_permissions_delete on public.role_permissions for delete to authenticated
  using ((select private.has_permission(hotel_id, 'roles.manage')));

create policy members_select on public.hotel_members for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy members_insert on public.hotel_members for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'people.manage')));
create policy members_update on public.hotel_members for update to authenticated
  using ((select private.has_permission(hotel_id, 'people.manage')))
  with check ((select private.has_permission(hotel_id, 'people.manage')));

create policy member_roles_select on public.member_roles for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy member_roles_insert on public.member_roles for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'roles.manage'))
    or ((select private.has_permission(hotel_id, 'people.manage')) and not (select private.is_admin_role(role_id))));
create policy member_roles_delete on public.member_roles for delete to authenticated
  using ((select private.has_permission(hotel_id, 'roles.manage'))
    or ((select private.has_permission(hotel_id, 'people.manage')) and not (select private.is_admin_role(role_id))));

create policy departments_select on public.departments for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy departments_insert on public.departments for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'people.manage')));
create policy departments_update on public.departments for update to authenticated
  using ((select private.has_permission(hotel_id, 'people.manage')))
  with check ((select private.has_permission(hotel_id, 'people.manage')));

create policy member_departments_select on public.member_departments for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy member_departments_insert on public.member_departments for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'people.manage')));
create policy member_departments_delete on public.member_departments for delete to authenticated
  using ((select private.has_permission(hotel_id, 'people.manage')));

create policy audit_select on public.audit_events for select to authenticated
  using ((select private.has_permission(hotel_id, 'audit.view')));

grant select on public.hotels, public.hotel_settings, public.profiles, public.permissions,
  public.roles, public.role_permissions, public.hotel_members, public.member_roles,
  public.departments, public.member_departments, public.audit_events to authenticated;

grant update (timezone, default_locale, currency, operational_day_start, branding) on public.hotel_settings to authenticated;
grant update (display_name, locale) on public.profiles to authenticated;
grant insert (hotel_id, key, name) on public.roles to authenticated;
grant update (name) on public.roles to authenticated;
grant delete on public.roles to authenticated;
grant insert, delete on public.role_permissions to authenticated;
grant insert (hotel_id, user_id, username) on public.hotel_members to authenticated;
grant update (username, status) on public.hotel_members to authenticated;
grant insert, delete on public.member_roles to authenticated;
grant insert (hotel_id, key, name, sort_order) on public.departments to authenticated;
grant update (name, active, sort_order) on public.departments to authenticated;
grant insert, delete on public.member_departments to authenticated;
