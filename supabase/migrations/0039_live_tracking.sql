-- تتبع المندوب على الطلب.
--
-- العميل بيسأل «هو فين؟» كل ما الطلب يتأخر، وبدل ما يتصل بيه (والرقم بقى
-- مستخبي في المحادثة) بنخلي المندوب يبعت مكانه وهو في الطريق، والعميل
-- يشوفه. آخر مكان بس اللي بنخزنه: تاريخ كامل للمسارات مش محتاجينه وهيكون
-- بيانات شخصية على الفاضي.

alter table public.orders
  add column if not exists driver_lat double precision,
  add column if not exists driver_lng double precision,
  add column if not exists driver_seen_at timestamptz;

-- المندوب بيسجل مكانه، وهو المستلم للطلب بس، وفي مرحلة الاستلام أو الطريق.
create or replace function public.set_driver_position(
  p_order_id uuid,
  p_lat double precision,
  p_lng double precision
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := public.current_uid();
  v_order public.orders;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if p_lat is null or p_lng is null
     or p_lat < -90 or p_lat > 90 or p_lng < -180 or p_lng > 180 then
    raise exception 'bad_position';
  end if;
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then raise exception 'order_not_found'; end if;
  if v_order.driver_id is distinct from v_uid then raise exception 'not_your_order'; end if;
  if v_order.status not in ('prep', 'way') then
    raise exception 'tracking_closed:%', v_order.status;
  end if;
  update public.orders
     set driver_lat = p_lat,
         driver_lng = p_lng,
         driver_seen_at = now()
   where id = p_order_id;
  return jsonb_build_object('ok', true);
end
$fn$;

grant execute on function public.set_driver_position(uuid, double precision, double precision) to authenticated;
