-- Audit fixes, batch 1 (dangerous items 1, 2 backend half, 6, 7)
-- Applied 2026-12-14 (EET) by the audit task.

-- ===== 1. Self-declared drivers stop being drivers until the platform approves them.
create or replace function public.my_role()
returns text
language sql
stable security definer
set search_path to ''
as $$
  select coalesce((
    select case
             when p.role = 'driver'
              and coalesce((select a.status from public.driver_approvals a where a.driver_id = auth.uid()), 'pending') <> 'approved'
             then 'driver_pending'
             else p.role
           end
    from public.profiles p
    where p.id = auth.uid()), 'anonymous');
$$;

-- claim_order: tell a not-yet-approved driver why, instead of "not_driver".
create or replace function public.claim_order(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_limit numeric;
  v_held numeric;
  v_approval text;
  v_row public.orders;
begin
  if v_uid is null then
    raise exception 'not_signed_in';
  end if;
  v_approval := public.driver_approval_status(v_uid);
  if v_approval <> 'approved' then
    return jsonb_build_object('ok', false, 'reason', 'not_approved', 'approval', v_approval);
  end if;
  if public.my_role() <> 'driver' then
    raise exception 'not_driver';
  end if;
  v_limit := public.driver_cash_limit();
  v_held := public.driver_cash_held(v_uid);
  if v_limit is not null and v_limit > 0 and v_held >= v_limit then
    return jsonb_build_object(
      'ok', false, 'reason', 'cash_limit', 'held', v_held, 'limit', v_limit);
  end if;

  update public.orders
     set driver_id = v_uid,
         taken_at = now(),
         status = 'prep'
   where id = p_order_id
     and driver_id is null
     and status = 'prep'
  returning * into v_row;
  if v_row.id is null then
    return jsonb_build_object('ok', false, 'reason', 'taken');
  end if;
  return jsonb_build_object(
    'ok', true, 'order', to_jsonb(v_row), 'held', v_held, 'limit', v_limit);
end;
$fn$;

-- ===== 2 (backend half). A safe list for drivers before they take an order:
-- no customer phone, no address, no coordinates.
create or replace function public.available_orders()
returns table (
  id uuid,
  order_number text,
  store_name text,
  store_id text,
  distance_km numeric,
  delivery_fee numeric,
  total numeric,
  items_count int,
  created_at timestamptz
)
language sql
stable security definer
set search_path to ''
as $$
  select o.id, o.order_number, o.store_name, o.store_id, o.distance_km,
         o.delivery_fee, o.total,
         coalesce(jsonb_array_length(case when jsonb_typeof(o.items) = 'array' then o.items else '[]'::jsonb end), 0),
         o.created_at
    from public.orders o
   where public.my_role() = 'driver'
     and o.status = 'prep'
     and o.driver_id is null
   order by o.created_at asc;
$$;
revoke all on function public.available_orders() from public, anon;
grant execute on function public.available_orders() to authenticated;

-- ===== 6. The delivery price the customer saw must be the price charged.
create or replace function public.place_order(p_store_id text, p_address text, p_payment_method text, p_items jsonb, p_lat double precision default null, p_lng double precision default null, p_quoted_fee numeric default null, p_coupon text default null)
returns orders
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_profile public.profiles;
  v_store public.stores;
  v_menu public.menu_items;
  v_item jsonb;
  v_qty int;
  v_items jsonb := '[]'::jsonb;
  v_subtotal numeric := 0;
  v_fee numeric := 0;
  v_total numeric := 0;
  v_email text;
  v_row public.orders;
  v_distance numeric := null;
  v_fee_source text := 'store';
  v_fee_driver uuid := null;
  v_tier int := 0;
  v_driver uuid := null;
  v_dprice numeric := null;
  v_dlat double precision;
  v_dlng double precision;
  v_a double precision;
  v_unit numeric;
  v_row_item jsonb;
  v_variant_name text;
  v_variant public.menu_item_variants;
  v_addon_name text;
  v_addon public.menu_item_addons;
  v_addons jsonb;
  v_coupon jsonb;
  v_discount numeric := 0;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_profile from public.profiles where id = v_uid;
  if v_profile.id is null then raise exception 'profile_missing' using errcode = '28000'; end if;
  if p_address is null or length(btrim(p_address)) < 6 then raise exception 'address_too_short'; end if;
  if p_payment_method is null or p_payment_method not in ('cash', 'card') then raise exception 'bad_payment_method'; end if;
  select * into v_store from public.stores where id = p_store_id and active;
  if v_store.id is null then raise exception 'store_not_found'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'empty_cart'; end if;
  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := coalesce((v_item ->> 'qty')::int, 0);
    if v_qty < 1 or v_qty > 99 then raise exception 'bad_quantity'; end if;
    select * into v_menu from public.menu_items m where m.store_id = p_store_id and m.name = (v_item ->> 'name') and m.available limit 1;
    if v_menu.id is null then raise exception 'item_not_available:%', coalesce(v_item ->> 'name', '?'); end if;
    v_unit := v_menu.price;
    v_row_item := jsonb_build_object('name', v_menu.name, 'price', v_menu.price, 'qty', v_qty);
    v_variant_name := nullif(btrim(coalesce(v_item ->> 'variant', '')), '');
    if v_variant_name is not null then
      select * into v_variant from public.menu_item_variants mv
        where mv.item_id = v_menu.id and mv.name = v_variant_name limit 1;
      if v_variant.id is null then
        raise exception 'variant_not_available:%', v_variant_name;
      end if;
      v_unit := v_variant.price;
      v_row_item := v_row_item || jsonb_build_object('variant', v_variant.name, 'variant_price', v_variant.price);
    end if;
    v_addons := '[]'::jsonb;
    if v_item ? 'addons' and jsonb_typeof(v_item -> 'addons') = 'array' then
      for v_addon_name in select jsonb_array_elements_text(v_item -> 'addons') loop
        v_addon_name := btrim(v_addon_name);
        continue when v_addon_name = '';
        select * into v_addon from public.menu_item_addons ma
          where ma.item_id = v_menu.id and ma.name = v_addon_name limit 1;
        if v_addon.id is null then
          raise exception 'addon_not_available:%', v_addon_name;
        end if;
        v_unit := v_unit + v_addon.price;
        v_addons := v_addons || jsonb_build_object('name', v_addon.name, 'price', v_addon.price);
      end loop;
    end if;
    if jsonb_array_length(v_addons) > 0 then
      v_row_item := v_row_item || jsonb_build_object('addons', v_addons);
    end if;
    v_row_item := v_row_item || jsonb_build_object('price', v_unit);
    v_items := v_items || v_row_item;
    v_subtotal := v_subtotal + (v_unit * v_qty);
  end loop;
  if coalesce(v_store.min_order_amount, 0) > 0 and v_subtotal < v_store.min_order_amount then
    raise exception 'min_order:%', trim(to_char(v_store.min_order_amount, 'FM999999990.##'));
  end if;
  if p_coupon is not null and btrim(p_coupon) <> '' then
    v_coupon := public.coupon_apply(p_store_id, p_coupon, v_subtotal, v_uid);
    if not coalesce((v_coupon ->> 'ok')::boolean, false) then
      raise exception '%', coalesce(v_coupon ->> 'reason', 'coupon_invalid');
    end if;
    v_discount := coalesce((v_coupon ->> 'discount')::numeric, 0);
  end if;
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
      v_fee := v_dprice; v_fee_source := 'driver'; v_fee_driver := v_driver;
    else
      v_fee := case v_tier when 1 then 20 when 2 then 25 when 3 then 35 else 45 end; v_fee_source := 'platform'; v_fee_driver := null;
    end if;
  else
    v_fee := coalesce(v_store.delivery_fee, 0); v_fee_source := 'store'; v_fee_driver := null;
  end if;
  -- سعر التوصيل المحسوب بالمسافة لازم يكون العميل شافه ووافق عليه.
  if p_quoted_fee is null and v_fee_source <> 'store' then
    raise exception 'fee_required:%', v_fee::text;
  end if;
  if p_quoted_fee is not null and abs(v_fee - p_quoted_fee) >= 0.01 then
    raise exception 'fee_changed:%', v_fee::text;
  end if;
  v_total := v_subtotal + v_fee - v_discount;
  select u.email into v_email from auth.users u where u.id = v_uid;
  insert into public.orders (order_number, phone, owner_phone, store_name, store_id, items, subtotal, delivery_fee, total, address, payment_method, status, customer_id, customer_email, distance_km, fee_source, fee_driver_id, customer_lat, customer_lng, coupon_code, discount_amount)
  values (nextval('public.orders_number_seq')::text, coalesce(v_profile.phone, ''), v_store.owner_phone, v_store.name, v_store.id, v_items, v_subtotal, v_fee, v_total, btrim(p_address), p_payment_method, 'new', v_uid, v_email, v_distance, v_fee_source, v_fee_driver, p_lat, p_lng, nullif(btrim(coalesce(p_coupon, '')), ''), v_discount)
  returning * into v_row;
  if v_discount > 0 and v_coupon is not null and (v_coupon ->> 'coupon_id') is not null then
    insert into public.coupon_redemptions (coupon_id, user_id, order_id, amount)
    values ((v_coupon ->> 'coupon_id')::uuid, v_uid, v_row.id, v_discount)
    on conflict (coupon_id, user_id) do nothing;
    update public.coupons c set used_count = c.used_count + 1
      where c.id = (v_coupon ->> 'coupon_id')::uuid;
  end if;
  return v_row;
end;
$fn$;

-- ===== 7. The public store list stops handing out merchant phone numbers and account ids.
revoke select on table public.stores from anon;
grant select (
  id, name, category, emoji, delivery_fee, rating, rating_count,
  delivery_min_minutes, delivery_max_minutes, latitude, longitude,
  active, open_time, close_time, auto_hours, min_order_amount,
  created_at, updated_at
) on public.stores to anon;
