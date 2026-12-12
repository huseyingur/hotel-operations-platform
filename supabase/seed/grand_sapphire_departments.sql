-- Departments of the live hotel (already applied to the production project).
-- Re-runnable: existing rows are left alone.
insert into public.departments (hotel_id, key, name, sort_order)
select h.id, d.key, d.name, d.ord
from public.hotels h
cross join (values
  ('reception',   'Resepsiyon',          1),
  ('switchboard', 'Santral',             2),
  ('residence',   'Rezidans Resepsiyon', 3),
  ('bell_buggy',  'Bell & Buggy',        4)
) as d(key, name, ord)
where h.slug = 'grand-sapphire'
on conflict (hotel_id, key) do nothing;
