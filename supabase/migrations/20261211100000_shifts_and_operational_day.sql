-- 0002 shifts: shift definitions (data, not constants), assignments, operational day helpers.

create table public.shift_definitions (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  code text not null check (code ~ '^[A-Z0-9]{1,3}$'),
  name text not null check (length(btrim(name)) between 1 and 80),
  kind text not null check (kind in ('core','staffing')),
  start_time time not null,
  end_time time not null check (end_time <> start_time),
  active boolean not null default true,
  sort_order integer not null default 0,
  unique (hotel_id, code),
  unique (hotel_id, id)
);

create table public.shift_assignments (
  id uuid primary key default gen_random_uuid(),
  hotel_id uuid not null references public.hotels(id) on delete cascade,
  member_id uuid not null,
  business_date date not null,
  shift_id uuid not null,
  source text not null default 'manual' check (source in ('manual','import')),
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  foreign key (hotel_id, member_id) references public.hotel_members(hotel_id, id) on delete cascade,
  foreign key (hotel_id, shift_id) references public.shift_definitions(hotel_id, id),
  unique (member_id, business_date, shift_id)
);
create index shift_assignments_day on public.shift_assignments (hotel_id, business_date);

-- Business (operational) date of an instant for a hotel: the day starts at operational_day_start.
create function private.business_date(h uuid, ts timestamptz) returns date
language sql stable security definer set search_path = '' as $$
  select ((ts at time zone hs.timezone) - hs.operational_day_start::interval)::date
  from public.hotel_settings hs
  where hs.hotel_id = h and (select private.is_member(h));
$$;

-- Real time window of a shift on a business date. Shifts starting before the day start belong
-- to the next calendar day (for example C 00:00-08:00 of business date D runs on D+1).
create function private.shift_window(p_shift uuid, p_date date) returns tstzrange
language sql stable security definer set search_path = '' as $$
  select tstzrange(
    s.ts_start,
    s.ts_start + make_interval(mins => ((extract(epoch from (sd.end_time - sd.start_time))::int / 60) + 1440) % 1440),
    '[)')
  from public.shift_definitions sd
  join public.hotel_settings hs on hs.hotel_id = sd.hotel_id
  cross join lateral (
    select ((p_date
             + case when sd.start_time < hs.operational_day_start then interval '1 day' else interval '0' end
             + sd.start_time) at time zone hs.timezone) as ts_start
  ) s
  where sd.id = p_shift and (select private.is_member(sd.hotel_id));
$$;

revoke all on function private.business_date(uuid, timestamptz), private.shift_window(uuid, date) from public;
grant execute on function private.business_date(uuid, timestamptz), private.shift_window(uuid, date) to authenticated;

create function private.seed_default_shifts(h uuid) returns void
language sql security definer set search_path = '' as $$
  insert into public.shift_definitions (hotel_id, code, name, kind, start_time, end_time, sort_order) values
    (h,'A','Morning','core','08:00','16:00',1),
    (h,'B','Evening','core','16:00','00:00',2),
    (h,'C','Night','core','00:00','08:00',3),
    (h,'D','Mid D','staffing','12:00','20:00',4),
    (h,'E','Mid E','staffing','09:00','18:00',5),
    (h,'F','Mid F','staffing','10:00','18:00',6),
    (h,'M','Late M','staffing','18:00','02:00',7);
$$;
revoke all on function private.seed_default_shifts(uuid) from public;

alter function private.bootstrap_hotel(text, text, text, text) rename to bootstrap_hotel_core;
create function private.bootstrap_hotel(p_name text, p_slug text,
  p_timezone text default 'Europe/Nicosia', p_locale text default 'tr') returns uuid
language plpgsql security definer set search_path = '' as $$
declare h uuid;
begin
  h := private.bootstrap_hotel_core(p_name, p_slug, p_timezone, p_locale);
  perform private.seed_default_shifts(h);
  return h;
end $$;
revoke all on function private.bootstrap_hotel(text, text, text, text), private.bootstrap_hotel_core(text, text, text, text) from public;

create trigger audit_shift_definitions after insert or update or delete on public.shift_definitions
  for each row execute function private.audit_row();
create trigger audit_shift_assignments after insert or update or delete on public.shift_assignments
  for each row execute function private.audit_row();

alter table public.shift_definitions enable row level security;
alter table public.shift_assignments enable row level security;

create policy shift_defs_select on public.shift_definitions for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy shift_defs_insert on public.shift_definitions for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'shifts.manage')));
create policy shift_defs_update on public.shift_definitions for update to authenticated
  using ((select private.has_permission(hotel_id, 'shifts.manage')))
  with check ((select private.has_permission(hotel_id, 'shifts.manage')));

create policy shift_assign_select on public.shift_assignments for select to authenticated
  using ((select private.is_member(hotel_id)));
create policy shift_assign_insert on public.shift_assignments for insert to authenticated
  with check ((select private.has_permission(hotel_id, 'shifts.manage')));
create policy shift_assign_delete on public.shift_assignments for delete to authenticated
  using ((select private.has_permission(hotel_id, 'shifts.manage')));

grant select on public.shift_definitions, public.shift_assignments to authenticated;
grant insert (hotel_id, code, name, kind, start_time, end_time, sort_order) on public.shift_definitions to authenticated;
grant update (name, start_time, end_time, active, sort_order) on public.shift_definitions to authenticated;
grant insert (hotel_id, member_id, business_date, shift_id, source) on public.shift_assignments to authenticated;
grant delete on public.shift_assignments to authenticated;
