-- Item 38: first-order offer. Server prices it; the client only shows what the server says.

insert into public.app_settings(key, value) values
  ('first_order_percent', '15'),
  ('first_order_min_subtotal', '60'),
  ('first_order_max_discount', '25')
on conflict (key) do nothing;

create or replace function public.offer_settings()
returns jsonb
language sql
stable security definer
set search_path to ''
as $$
  select jsonb_build_object(
    'percent', coalesce((select nullif(btrim(value),'')::numeric from public.app_settings where key='first_order_percent'), 0),
    'min_subtotal', coalesce((select nullif(btrim(value),'')::numeric from public.app_settings where key='first_order_min_subtotal'), 0),
    'max_discount', coalesce((select nullif(btrim(value),'')::numeric from public.app_settings where key='first_order_max_discount'), 0));
$$;

-- هل العميل ده لسه مستحق لعرض أول طلب؟
create or replace function public.first_order_offer()
returns jsonb
language plpgsql
stable security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_orders int := 0;
  v_used int := 0;
  v_cfg jsonb;
  v_percent numeric;
  v_min numeric;
  v_max numeric;
begin
  if v_uid is null then
    return jsonb_build_object('eligible', false, 'pricing_ready', true);
  end if;
  select count(*) into v_orders from public.orders o
   where o.customer_id = v_uid and o.status = 'done';
  select count(*) into v_used from public.orders o
   where o.customer_id = v_uid and o.discount_amount > 0 and o.coupon_code is null
     and o.status not in ('cancelled', 'rejected');
  v_cfg := public.offer_settings();
  v_percent := coalesce((v_cfg->>'percent')::numeric, 0);
  v_min := coalesce((v_cfg->>'min_subtotal')::numeric, 0);
  v_max := coalesce((v_cfg->>'max_discount')::numeric, 0);
  return jsonb_build_object(
    'eligible', (v_orders = 0 and v_used = 0),
    'pricing_ready', v_percent > 0,
    'label', 'خصم ' || trim(to_char(v_percent, 'FM999999990.##')) || '% على أول طلب · لطلبات من '
             || trim(to_char(v_min, 'FM999999990.##')) || ' ج.م',
    'kind', 'percent',
    'value', v_percent,
    'min_subtotal', v_min,
    'max_discount', v_max);
end;
$fn$;
revoke all on function public.first_order_offer() from public, anon;
grant execute on function public.first_order_offer() to authenticated;

-- حساب السلة (والخصم) في مكان واحد، بيستخدمه quote_order و place_order
create or replace function public.price_cart(p_store_id text, p_items jsonb, p_lat double precision, p_lng double precision, p_apply_offer boolean, p_coupon text, p_uid uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to ''
as $fn$
declare
  v_store public.stores;
  v_menu public.menu_items;
  v_item jsonb;
  v_item_id text;
  v_qty int;
  v_unit numeric;
  v_subtotal numeric := 0;
  v_variant public.menu_item_variants;
  v_variant_name text;
  v_addon public.menu_item_addons;
  v_addon_name text;
  v_fee numeric := 0;
  v_source text := 'store';
  v_tier int := 0;
  v_distance numeric := null;
  v_dlat double precision;
  v_dlng double precision;
  v_a double precision;
  v_driver uuid;
  v_dprice numeric;
  v_coupon jsonb;
  v_discount numeric := 0;
  v_offer jsonb;
  v_cfg jsonb;
  v_percent numeric;
  v_min numeric;
  v_max numeric;
  v_orders int := 0;
  v_used int := 0;
  v_offer_discount numeric := 0;
begin
  select * into v_store from public.stores where id = p_store_id and active;
  if v_store.id is null then raise exception 'store_not_found'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'empty_cart';
  end if;
  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := coalesce((v_item ->> 'qty')::int, 0);
    if v_qty < 1 or v_qty > 99 then raise exception 'bad_quantity'; end if;
    v_item_id := nullif(btrim(coalesce(v_item ->> 'id', '')), '');
    v_menu := null;
    if v_item_id is not null then
      select * into v_menu from public.menu_items m
        where m.store_id = p_store_id and m.id::text = v_item_id and m.available limit 1;
    end if;
    if v_menu.id is null then
      select * into v_menu from public.menu_items m
        where m.store_id = p_store_id and m.name = (v_item ->> 'name') and m.available limit 1;
    end if;
    if v_menu.id is null then raise exception 'item_not_available:%', coalesce(v_item ->> 'name', '?'); end if;
    v_unit := v_menu.price;
    v_variant_name := nullif(btrim(coalesce(v_item ->> 'variant', '')), '');
    if v_variant_name is not null then
      select * into v_variant from public.menu_item_variants mv
        where mv.item_id = v_menu.id and mv.name = v_variant_name limit 1;
      if v_variant.id is null then raise exception 'variant_not_available:%', v_variant_name; end if;
      v_unit := v_variant.price;
    end if;
    if v_item ? 'addons' and jsonb_typeof(v_item -> 'addons') = 'array' then
      for v_addon_name in select jsonb_array_elements_text(v_item -> 'addons') loop
        v_addon_name := btrim(v_addon_name);
        continue when v_addon_name = '';
        select * into v_addon from public.menu_item_addons ma
          where ma.item_id = v_menu.id and ma.name = v_addon_name limit 1;
        if v_addon.id is null then raise exception 'addon_not_available:%', v_addon_name; end if;
        v_unit := v_unit + v_addon.price;
      end loop;
    end if;
    v_subtotal := v_subtotal + (v_unit * v_qty);
  end loop;
  if p_lat is not null and p_lng is not null
     and v_store.latitude is not null and v_store.longitude is not null
     and p_lat between -90 and 90 and p_lng between -180 and 180 then
    v_dlat := radians(p_lat - v_store.latitude);
    v_dlng := radians(p_lng - v_store.longitude);
    v_a := power(sin(v_dlat / 2), 2) + cos(radians(v_store.latitude)) * cos(radians(p_lat)) * power(sin(v_dlng / 2), 2);
    v_distance := round((2 * 6371.0 * asin(least(1.0, sqrt(v_a))))::numeric, 2);
    v_tier := case when v_distance < 2 then 1 when v_distance < 5 then 2 when v_distance <= 10 then 3 else 4 end;
    select d.driver_id, case v_tier when 1 then d.price_1 when 2 then d.price_2 when 3 then d.price_3 else d.price_4 end
      into v_driver, v_dprice
      from public.driver_pricing d join public.profiles pr on pr.id = d.driver_id and pr.role = 'driver'
      where d.available and (case v_tier when 1 then d.price_1 when 2 then d.price_2 when 3 then d.price_3 else d.price_4 end) > 0
      order by (case v_tier when 1 then d.price_1 when 2 then d.price_2 when 3 then d.price_3 else d.price_4 end) asc
      limit 1;
    if v_driver is not null and v_dprice is not null then
      v_fee := v_dprice; v_source := 'driver';
    else
      v_fee := case v_tier when 1 then 20 when 2 then 25 when 3 then 35 else 45 end; v_source := 'platform';
    end if;
  else
    v_fee := coalesce(v_store.delivery_fee, 0); v_source := 'store';
  end if;
  if p_coupon is not null and btrim(p_coupon) <> '' then
    v_coupon := public.coupon_apply(p_store_id, p_coupon, v_subtotal, p_uid);
    if not coalesce((v_coupon ->> 'ok')::boolean, false) then
      raise exception '%', coalesce(v_coupon ->> 'reason', 'coupon_invalid');
    end if;
    v_discount := coalesce((v_coupon ->> 'discount')::numeric, 0);
  elsif p_apply_offer and p_uid is not null then
    select count(*) into v_orders from public.orders o where o.customer_id = p_uid and o.status = 'done';
    select count(*) into v_used from public.orders o
     where o.customer_id = p_uid and o.discount_amount > 0 and o.coupon_code is null
       and o.status not in ('cancelled', 'rejected');
    v_cfg := public.offer_settings();
    v_percent := coalesce((v_cfg->>'percent')::numeric, 0);
    v_min := coalesce((v_cfg->>'min_subtotal')::numeric, 0);
    v_max := coalesce((v_cfg->>'max_discount')::numeric, 0);
    if v_orders = 0 and v_used = 0 and v_percent > 0 and v_subtotal >= v_min then
      v_offer_discount := round(v_subtotal * v_percent / 100, 2);
      if v_max > 0 and v_offer_discount > v_max then v_offer_discount := v_max; end if;
      v_discount := v_offer_discount;
    end if;
  end if;
  return jsonb_build_object(
    'subtotal', v_subtotal,
    'delivery_fee', v_fee,
    'discount_amount', v_discount,
    'total', v_subtotal + v_fee - v_discount,
    'fee_source', v_source,
    'distance_km', v_distance,
    'tier', v_tier);
end;
$fn$;
revoke all on function public.price_cart(text, jsonb, double precision, double precision, boolean, text, uuid) from public, anon;
grant execute on function public.price_cart(text, jsonb, double precision, double precision, boolean, text, uuid) to authenticated;

create or replace function public.quote_order(p_store_id text, p_items jsonb, p_lat double precision default null, p_lng double precision default null)
returns jsonb
language plpgsql
stable security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_quote jsonb;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_quote := public.price_cart(p_store_id, p_items, p_lat, p_lng, true, null, v_uid);
  return jsonb_build_object(
    'subtotal', (v_quote->>'subtotal')::numeric,
    'delivery_fee', (v_quote->>'delivery_fee')::numeric,
    'discount_amount', (v_quote->>'discount_amount')::numeric,
    'total', (v_quote->>'total')::numeric);
end;
$fn$;
revoke all on function public.quote_order(text, jsonb, double precision, double precision) from public, anon;
grant execute on function public.quote_order(text, jsonb, double precision, double precision) to authenticated;

-- طلب واحد بس بالخصم لكل عميل، ومش بيمنع كوبونات
create unique index if not exists orders_one_discounted_order
  on public.orders (customer_id)
  where discount_amount > 0 and coupon_code is null;
