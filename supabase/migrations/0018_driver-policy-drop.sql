-- Driver privacy: the old broad select on unassigned prep orders is gone.
-- Drivers get their list from available_orders() only.
drop policy if exists orders_driver_select_available on public.orders;

-- available_orders(): additive fields for multi-order trips.
drop function if exists public.available_orders();
create function public.available_orders()
returns table (
  id uuid,
  order_number text,
  store_name text,
  store_id text,
  distance_km numeric,
  delivery_fee numeric,
  total numeric,
  items_count int,
  created_at timestamptz,
  on_my_way boolean,
  detour_km numeric
)
language sql
stable security definer
set search_path to ''
as $$
  with me as (select auth.uid() as uid),
  active_points as (
    -- الأماكن اللي المندوب رايحها فعلاً في طلباته الحالية
    select s.latitude as lat, s.longitude as lng
      from public.orders o
      join public.stores s on s.id = o.store_id
     where o.driver_id = (select uid from me)
       and o.status in ('prep', 'way')
       and s.latitude is not null and s.longitude is not null
    union all
    select o.customer_lat, o.customer_lng
      from public.orders o
     where o.driver_id = (select uid from me)
       and o.status in ('prep', 'way')
       and o.customer_lat is not null and o.customer_lng is not null
  ),
  cand as (
    select o.id, o.order_number, o.store_name, o.store_id, o.distance_km,
           o.delivery_fee, o.total,
           coalesce(jsonb_array_length(case when jsonb_typeof(o.items) = 'array' then o.items else '[]'::jsonb end), 0) as items_count,
           o.created_at,
           s.latitude as slat, s.longitude as slng
      from public.orders o
      left join public.stores s on s.id = o.store_id
     where public.my_role() = 'driver'
       and o.status = 'prep'
       and o.driver_id is null
  )
  select c.id, c.order_number, c.store_name, c.store_id, c.distance_km,
         c.delivery_fee, c.total, c.items_count, c.created_at,
         coalesce(d.detour_km is not null and d.detour_km <= 2, false) as on_my_way,
         d.detour_km
    from cand c
    left join lateral (
      select round(min(2 * 6371.0 * asin(least(1.0, sqrt(
               power(sin(radians(p.lat - c.slat) / 2), 2)
             + cos(radians(c.slat)) * cos(radians(p.lat))
             * power(sin(radians(p.lng - c.slng) / 2), 2)
             ))))::numeric, 2) as detour_km
        from active_points p
       where c.slat is not null and c.slng is not null
    ) d on true
   order by c.created_at asc;
$$;
revoke all on function public.available_orders() from public, anon;
grant execute on function public.available_orders() to authenticated;
