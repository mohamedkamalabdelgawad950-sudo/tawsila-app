-- Item 11 (wave 5): the customer sees where the driver is, and never gets his phone.
create table if not exists public.driver_locations (
  driver_id uuid primary key references public.profiles(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  accuracy_m numeric,
  updated_at timestamptz not null default now()
);
alter table public.driver_locations enable row level security;
revoke all on table public.driver_locations from anon, authenticated;
-- مفيش قراءة مباشرة: القراءة بس من الدالة وبس لعميل الطلب

create or replace function public.set_driver_location(p_lat double precision, p_lng double precision, p_accuracy numeric default null)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if public.my_role() <> 'driver' then raise exception 'not_driver'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'bad_location';
  end if;
  insert into public.driver_locations (driver_id, lat, lng, accuracy_m, updated_at)
  values (v_uid, p_lat, p_lng, p_accuracy, now())
  on conflict (driver_id) do update
    set lat = excluded.lat, lng = excluded.lng,
        accuracy_m = excluded.accuracy_m, updated_at = now();
  return jsonb_build_object('ok', true);
end;
$fn$;
revoke all on function public.set_driver_location(double precision, double precision, numeric) from public, anon;
grant execute on function public.set_driver_location(double precision, double precision, numeric) to authenticated;

-- العميل بس، ولسه بيستلم: مكان المندوب من غير رقم ولا اسم ولا عنوان
create or replace function public.order_tracking(p_order_id uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_order public.orders;
  v_loc public.driver_locations;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then raise exception 'order_not_found'; end if;
  if v_order.customer_id is distinct from v_uid then raise exception 'not_your_order'; end if;
  if v_order.driver_id is null or v_order.status not in ('prep', 'way') then
    return jsonb_build_object('ok', true, 'status', v_order.status, 'driver', null,
                              'reason', 'no_driver_yet');
  end if;
  select * into v_loc from public.driver_locations where driver_id = v_order.driver_id;
  if v_loc.driver_id is null or v_loc.updated_at < now() - interval '5 minutes' then
    return jsonb_build_object('ok', true, 'status', v_order.status, 'driver', null,
                              'reason', 'location_stale');
  end if;
  return jsonb_build_object(
    'ok', true,
    'status', v_order.status,
    'driver', jsonb_build_object(
      'lat', v_loc.lat,
      'lng', v_loc.lng,
      'accuracy_m', v_loc.accuracy_m,
      'updated_at', v_loc.updated_at),
    'dropoff', jsonb_build_object('lat', v_order.customer_lat, 'lng', v_order.customer_lng));
end;
$fn$;
revoke all on function public.order_tracking(uuid) from public, anon;
grant execute on function public.order_tracking(uuid) to authenticated;
