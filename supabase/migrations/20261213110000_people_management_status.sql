-- 0007 member status and target lookup for service-role code paths (the service role has no table grants).

-- Auth user id of a member the actor may manage; raises when not allowed.
create function public.admin_member_user(p_actor uuid, p_member uuid) returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare uid uuid;
begin
  if not public.admin_can_manage_member(p_actor, p_member) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  select user_id into uid from public.hotel_members where id = p_member;
  return uid;
end $$;

-- Activate or deactivate a member (never yourself). Returns the auth user id so the caller can ban/unban it.
create function public.admin_set_member_status(p_actor uuid, p_member uuid, p_active boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid;
begin
  uid := public.admin_member_user(p_actor, p_member);
  if uid = p_actor then
    raise exception 'you cannot change your own status' using errcode = '23514';
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', p_actor)::text, true);
  update public.hotel_members set status = case when p_active then 'active' else 'inactive' end where id = p_member;
  return uid;
end $$;

revoke all on function public.admin_member_user(uuid, uuid), public.admin_set_member_status(uuid, uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.admin_member_user(uuid, uuid), public.admin_set_member_status(uuid, uuid, boolean)
  to service_role;
