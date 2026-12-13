-- 0006 people management: guarded creation of members (service role only), admin-protection for member updates.

create function private.member_is_admin(p_member uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.member_roles mr
    join public.roles r on r.id = mr.role_id
    where mr.member_id = p_member and r.key = 'admin');
$$;
revoke all on function private.member_is_admin(uuid) from public;
grant execute on function private.member_is_admin(uuid) to authenticated;

-- Permission check for a user id (service-role code paths have no auth.uid()).
create function private.user_has_permission(p_user uuid, h uuid, perm text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.hotel_members m
    join public.member_roles mr on mr.hotel_id = m.hotel_id and mr.member_id = m.id
    join public.role_permissions rp on rp.hotel_id = mr.hotel_id and rp.role_id = mr.role_id
    where m.hotel_id = h and m.user_id = p_user and m.status = 'active' and rp.permission_key = perm);
$$;
revoke all on function private.user_has_permission(uuid, uuid, text) from public;

-- Managers (people.manage) may not change an admin member unless they also hold roles.manage.
drop policy members_update on public.hotel_members;
create policy members_update on public.hotel_members for update to authenticated
  using ((select private.has_permission(hotel_id, 'people.manage'))
         and (not (select private.member_is_admin(id)) or (select private.has_permission(hotel_id, 'roles.manage'))))
  with check ((select private.has_permission(hotel_id, 'people.manage')));

-- May this actor manage (reset PIN, deactivate, change access of) that member?
create function public.admin_can_manage_member(p_actor uuid, p_member uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.hotel_members t
    where t.id = p_member
      and private.user_has_permission(p_actor, t.hotel_id, 'people.manage')
      and (not private.member_is_admin(t.id) or private.user_has_permission(p_actor, t.hotel_id, 'roles.manage')));
$$;

-- Creates profile + membership + roles + departments in one transaction.
-- The auth user must already exist (created by the server with the Auth admin API).
create function public.admin_create_member(
  p_actor uuid, p_hotel uuid, p_user uuid, p_username text, p_display_name text,
  p_roles uuid[], p_departments uuid[]
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare mid uuid; r uuid; d uuid;
begin
  if not private.user_has_permission(p_actor, p_hotel, 'people.manage') then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if exists (select 1 from public.roles where id = any (coalesce(p_roles, '{}')) and key = 'admin')
     and not private.user_has_permission(p_actor, p_hotel, 'roles.manage') then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  -- attribute the audit rows to the acting manager
  perform set_config('request.jwt.claims', json_build_object('sub', p_actor)::text, true);

  insert into public.profiles (id, display_name) values (p_user, btrim(p_display_name));
  insert into public.hotel_members (hotel_id, user_id, username)
    values (p_hotel, p_user, p_username) returning id into mid;
  foreach r in array coalesce(p_roles, '{}') loop
    insert into public.member_roles (hotel_id, member_id, role_id) values (p_hotel, mid, r);
  end loop;
  foreach d in array coalesce(p_departments, '{}') loop
    insert into public.member_departments (hotel_id, member_id, department_id) values (p_hotel, mid, d);
  end loop;
  return mid;
end $$;

revoke all on function public.admin_can_manage_member(uuid, uuid),
  public.admin_create_member(uuid, uuid, uuid, text, text, uuid[], uuid[])
  from public, anon, authenticated;
grant execute on function public.admin_can_manage_member(uuid, uuid),
  public.admin_create_member(uuid, uuid, uuid, text, text, uuid[], uuid[])
  to service_role;
