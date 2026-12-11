-- 0003 login throttling (service role only) and a permissions lookup for the signed-in user.

create table public.auth_attempts (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('user','ip')),
  key text not null check (length(key) between 1 and 200),
  success boolean not null,
  at timestamptz not null default now()
);
create index auth_attempts_key_time on public.auth_attempts (kind, key, at desc);
create index auth_attempts_at on public.auth_attempts (at);
alter table public.auth_attempts enable row level security; -- no policies and no grants: unreachable from the API

-- Seconds a client must still wait. Short, growing delays (never a hard lockout):
-- 5+ failures for one username in 15 minutes -> 15s, 30s, 60s ... capped at 5 min;
-- 30+ failures from one address -> same curve.
create function public.login_wait_seconds(p_user text, p_ip text) returns integer
language plpgsql stable security definer set search_path = '' as $$
declare
  nu int; ni int; lu timestamptz; li timestamptz;
  du numeric := 0; di numeric := 0;
begin
  select count(*), max(at) into nu, lu from public.auth_attempts
    where kind = 'user' and key = p_user and success = false and at > now() - interval '15 minutes';
  select count(*), max(at) into ni, li from public.auth_attempts
    where kind = 'ip' and key = p_ip and success = false and at > now() - interval '15 minutes';
  if nu >= 5 then du := least(300, 15 * power(2, nu - 5)) - extract(epoch from (now() - lu)); end if;
  if ni >= 30 then di := least(300, 15 * power(2, ni - 30)) - extract(epoch from (now() - li)); end if;
  return ceil(greatest(du, di, 0))::int;
end $$;

create function public.login_record(p_user text, p_ip text, p_success boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.auth_attempts (kind, key, success)
    values ('user', p_user, p_success), ('ip', p_ip, p_success);
  if p_success then
    delete from public.auth_attempts where kind = 'user' and key = p_user and success = false;
  end if;
  delete from public.auth_attempts where at < now() - interval '1 day';
end $$;

revoke all on function public.login_wait_seconds(text, text), public.login_record(text, text, boolean)
  from public, anon, authenticated;
grant execute on function public.login_wait_seconds(text, text), public.login_record(text, text, boolean)
  to service_role;

-- Permission keys of the signed-in user in one hotel (for server-side checks and UI hints; RLS stays the authority).
create function public.my_permissions(p_hotel uuid) returns setof text
language sql stable security definer set search_path = '' as $$
  select distinct rp.permission_key
  from public.hotel_members m
  join public.member_roles mr on mr.hotel_id = m.hotel_id and mr.member_id = m.id
  join public.role_permissions rp on rp.hotel_id = mr.hotel_id and rp.role_id = mr.role_id
  where m.hotel_id = p_hotel and m.user_id = (select auth.uid()) and m.status = 'active';
$$;
revoke all on function public.my_permissions(uuid) from public, anon;
grant execute on function public.my_permissions(uuid) to authenticated;
