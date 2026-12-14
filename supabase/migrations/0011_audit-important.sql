-- Audit fixes, batch 2 (important items 8, 9, 10, 11 + report totals)

-- ===== 8. No double orders when the customer taps twice.
alter table public.orders add column if not exists request_id text;
create unique index if not exists orders_request_id_key
  on public.orders (customer_id, request_id) where request_id is not null;

-- ===== 9. Merchant reject / driver abandon / customer cancel after acceptance.
alter table public.orders drop constraint if exists orders_status_check;
alter table public.orders add constraint orders_status_check
  check (status = any (array['new','prep','way','done','cancelled','rejected']));
alter table public.orders add column if not exists rejection_reason text;

drop policy if exists orders_auth_update_merchant on public.orders;
create policy orders_auth_update_merchant on public.orders
  for update to authenticated
  using (
    my_role() = 'merchant' and status = 'new'
    and (store_id = any (my_store_ids()) or (owner_phone is not null and owner_phone = my_phone()))
  )
  with check (
    my_role() = 'merchant'
    and status = any (array['prep','rejected'])
    and (store_id = any (my_store_ids()) or (owner_phone is not null and owner_phone = my_phone()))
  );

-- driver hands an order back to the pool (abandon)
create or replace function public.release_order(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_order public.orders;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then return jsonb_build_object('ok', false, 'reason', 'order_not_found'); end if;
  if v_order.driver_id is distinct from v_uid then return jsonb_build_object('ok', false, 'reason', 'not_your_order'); end if;
  if v_order.status <> 'prep' then return jsonb_build_object('ok', false, 'reason', 'bad_status'); end if;
  update public.orders
     set driver_id = null, taken_at = null
   where id = p_order_id and driver_id = v_uid and status = 'prep';
  if not found then return jsonb_build_object('ok', false, 'reason', 'bad_status'); end if;
  return jsonb_build_object('ok', true);
end;
$fn$;
revoke all on function public.release_order(uuid) from public, anon;
grant execute on function public.release_order(uuid) to authenticated;

-- guard must allow a driver to hand their own order back
create or replace function public.guard_driver_order_update()
returns trigger
language plpgsql
security definer
set search_path to ''
as $fn$
begin
  if public.my_role() <> 'driver' then return new; end if;
  -- المندوب بيسيب الطلب: نفس الحالة، ومن غير مندوب
  if old.driver_id = auth.uid() and new.driver_id is null and new.status = old.status then
    return new;
  end if;
  if old.driver_id is null then
    if new.status <> 'prep' or new.driver_id is null then raise exception 'bad_claim'; end if;
    return new;
  end if;
  if new.driver_id is distinct from old.driver_id then raise exception 'order_already_taken'; end if;
  if not (old.status = new.status
          or (old.status = 'prep' and new.status = 'way')
          or (old.status = 'way' and new.status = 'done')) then
    raise exception 'bad_status_transition:%->%', old.status, new.status;
  end if;
  return new;
end;
$fn$;

-- customer can cancel after the store accepted, as long as no driver took it
create or replace function public.cancel_order(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_order public.orders;
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then raise exception 'order_not_found'; end if;
  if v_order.customer_id is distinct from v_uid then raise exception 'not_your_order'; end if;
  if v_order.taken_at is not null or v_order.status not in ('new', 'prep') then
    raise exception 'too_late:%', v_order.status;
  end if;
  update public.orders
     set status = 'cancelled'
   where id = p_order_id and taken_at is null and status in ('new', 'prep')
   returning * into v_order;
  if v_order.id is null then raise exception 'too_late:racing'; end if;
  return jsonb_build_object('ok', true, 'status', v_order.status);
end;
$fn$;

-- ===== 10 + 11 + 8 in place_order: item id, store hours, idempotency key.
create or replace function public.place_order(p_store_id text, p_address text, p_payment_method text, p_items jsonb, p_lat double precision default null, p_lng double precision default null, p_quoted_fee numeric default null, p_coupon text default null, p_request_id text default null)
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
  v_item_id text;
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
  v_req text := nullif(btrim(coalesce(p_request_id, '')), '');
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_profile from public.profiles where id = v_uid;
  if v_profile.id is null then raise exception 'profile_missing' using errcode = '28000'; end if;
  -- نفس الطلب اتبعت قبل كده (النت قطع والعميل دوس تاني): بنرجع نفس الطلب
  if v_req is not null then
    select * into v_row from public.orders
     where customer_id = v_uid and request_id = v_req;
    if v_row.id is not null then return v_row; end if;
  end if;
  if p_address is null or length(btrim(p_address)) < 6 then raise exception 'address_too_short'; end if;
  if p_payment_method is null or p_payment_method not in ('cash', 'card') then raise exception 'bad_payment_method'; end if;
  select * into v_store from public.stores where id = p_store_id and active;
  if v_store.id is null then raise exception 'store_not_found'; end if;
  -- مواعيد العمل: المتجر المقفول ميقبلش طلبات
  if coalesce(v_store.auto_hours, false)
     and not public.store_in_hours(v_store.open_time, v_store.close_time, (now() at time zone 'Africa/Cairo')) then
    raise exception 'store_closed';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'empty_cart'; end if;
  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := coalesce((v_item ->> 'qty')::int, 0);
    if v_qty < 1 or v_qty > 99 then raise exception 'bad_quantity'; end if;
    -- الصنف بالمعرّف الأول (مش بالاسم)، عشان الأسماء المتكررة متحسبش سعر غلط
    v_item_id := nullif(btrim(coalesce(v_item ->> 'id', '')), '');
    v_menu := null;
    if v_item_id is not null then
      select * into v_menu from public.menu_items m
        where m.store_id = p_store_id and m.id::text = v_item_id and m.available
        limit 1;
    end if;
    if v_menu.id is null then
      select * into v_menu from public.menu_items m
        where m.store_id = p_store_id and m.name = (v_item ->> 'name') and m.available
        limit 1;
    end if;
    if v_menu.id is null then raise exception 'item_not_available:%', coalesce(v_item ->> 'name', '?'); end if;
    v_unit := v_menu.price;
    v_row_item := jsonb_build_object('name', v_menu.name, 'price', v_menu.price, 'qty', v_qty, 'item_id', v_menu.id);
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
  if p_quoted_fee is null and v_fee_source <> 'store' then
    raise exception 'fee_required:%', v_fee::text;
  end if;
  if p_quoted_fee is not null and abs(v_fee - p_quoted_fee) >= 0.01 then
    raise exception 'fee_changed:%', v_fee::text;
  end if;
  v_total := v_subtotal + v_fee - v_discount;
  select u.email into v_email from auth.users u where u.id = v_uid;
  begin
    insert into public.orders (order_number, phone, owner_phone, store_name, store_id, items, subtotal, delivery_fee, total, address, payment_method, status, customer_id, customer_email, distance_km, fee_source, fee_driver_id, customer_lat, customer_lng, coupon_code, discount_amount, request_id)
    values (nextval('public.orders_number_seq')::text, coalesce(v_profile.phone, ''), v_store.owner_phone, v_store.name, v_store.id, v_items, v_subtotal, v_fee, v_total, btrim(p_address), p_payment_method, 'new', v_uid, v_email, v_distance, v_fee_source, v_fee_driver, p_lat, p_lng, nullif(btrim(coalesce(p_coupon, '')), ''), v_discount, v_req)
    returning * into v_row;
  exception when unique_violation then
    select * into v_row from public.orders where customer_id = v_uid and request_id = v_req;
    return v_row;
  end;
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

-- ===== reports: rejected orders are closed, never sales, never open
create or replace function public.admin_report(p_from timestamp with time zone, p_to timestamp with time zone)
returns jsonb
language plpgsql
stable security definer
set search_path to ''
as $fn$
declare
  v_rate numeric;
  v_orders int;
  v_done int;
  v_cancelled int;
  v_open int;
  v_sales numeric;
  v_by_day jsonb;
  v_by_store jsonb;
begin
  if not public.is_platform_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to <= p_from then
    raise exception 'bad_range' using errcode = '22023';
  end if;
  select coalesce(nullif(value, '')::numeric, 0.05)
    into v_rate
    from public.app_settings
   where key = 'platform_commission_rate';
  if v_rate is null or v_rate < 0 or v_rate > 1 then
    v_rate := 0.05;
  end if;
  select count(*),
         count(*) filter (where status = 'done'),
         count(*) filter (where status in ('cancelled', 'rejected')),
         count(*) filter (where status not in ('done', 'cancelled', 'rejected')),
         coalesce(sum(total) filter (where status = 'done'), 0)
    into v_orders, v_done, v_cancelled, v_open, v_sales
    from public.orders
   where created_at >= p_from and created_at < p_to;
  select coalesce(jsonb_agg(row_json order by day), '[]'::jsonb)
    into v_by_day
    from (
      select (created_at at time zone 'Africa/Cairo')::date as day,
             jsonb_build_object(
               'day', to_char((created_at at time zone 'Africa/Cairo')::date, 'YYYY-MM-DD'),
               'orders', count(*),
               'done', count(*) filter (where status = 'done'),
               'sales', coalesce(sum(total) filter (where status = 'done'), 0)
             ) as row_json
        from public.orders
       where created_at >= p_from and created_at < p_to
       group by 1
    ) d;
  select coalesce(jsonb_agg(row_json order by ord desc, name), '[]'::jsonb)
    into v_by_store
    from (
      select store_name as name,
             count(*) as ord,
             jsonb_build_object(
               'store', coalesce(nullif(store_name, ''), 'متجر بدون اسم'),
               'orders', count(*),
               'sales', coalesce(sum(total) filter (where status = 'done'), 0)
             ) as row_json
        from public.orders
       where created_at >= p_from and created_at < p_to
         and status not in ('cancelled', 'rejected')
       group by 1
       order by 2 desc, 1
       limit 10
    ) s;
  return jsonb_build_object(
    'from', p_from, 'to', p_to, 'rate', v_rate,
    'orders', v_orders, 'done', v_done, 'cancelled', v_cancelled, 'open', v_open,
    'sales', v_sales, 'commission', round(v_sales * v_rate, 2),
    'by_day', v_by_day, 'by_store', v_by_store
  );
end;
$fn$;
