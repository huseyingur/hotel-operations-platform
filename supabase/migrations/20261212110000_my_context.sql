-- 0005 one round trip for the signed-in user's profile, membership, permissions, settings and lookup lists.
-- Replaces five or six separate queries per page. Returns nothing about hotels the user does not belong to.

create function public.my_context(p_slug text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := (select auth.uid());
  p record;
  m record;
  h uuid;
begin
  if uid is null then return null; end if;

  select pr.display_name, pr.locale into p from public.profiles pr where pr.id = uid;

  select hm.id as member_id, hm.username, ho.id as hotel_id, ho.name as hotel_name, ho.slug as hotel_slug
  into m
  from public.hotel_members hm
  join public.hotels ho on ho.id = hm.hotel_id
  where hm.user_id = uid and hm.status = 'active' and ho.slug = p_slug;
  h := m.hotel_id;

  return jsonb_build_object(
    'profile', case when p.display_name is null then null
                    else jsonb_build_object('display_name', p.display_name, 'locale', p.locale) end,
    'member', case when m.member_id is null then null
                   else jsonb_build_object('id', m.member_id, 'username', m.username,
                          'hotel', jsonb_build_object('id', m.hotel_id, 'name', m.hotel_name, 'slug', m.hotel_slug)) end,
    'permissions', coalesce((
        select jsonb_agg(distinct rp.permission_key)
        from public.member_roles mr
        join public.role_permissions rp on rp.hotel_id = mr.hotel_id and rp.role_id = mr.role_id
        where mr.member_id = m.member_id), '[]'::jsonb),
    'settings', (select jsonb_build_object('timezone', hs.timezone, 'day_start', hs.operational_day_start::text)
                 from public.hotel_settings hs where hs.hotel_id = h),
    'departments', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name) order by d.sort_order)
                             from public.departments d where d.hotel_id = h and d.active), '[]'::jsonb),
    'shifts', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'code', s.code, 'kind', s.kind) order by s.sort_order)
                        from public.shift_definitions s where s.hotel_id = h and s.active), '[]'::jsonb),
    'categories', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by c.sort_order)
                            from public.task_categories c where c.hotel_id = h and c.active), '[]'::jsonb)
  );
end $$;

revoke all on function public.my_context(text) from public, anon;
grant execute on function public.my_context(text) to authenticated;
