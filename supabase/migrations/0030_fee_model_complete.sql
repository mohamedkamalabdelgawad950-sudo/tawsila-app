-- ============================================================================
-- Tawsila: the service-fee model, exactly as it is on the live database at
-- 02:32 EET on 14/12/2026, for everything THIS worker touched.
--
-- Every function body below was read from pg_get_functiondef on the live
-- database at that time, not from memory or from an earlier draft. Nothing in
-- this file was executed against live to produce it.
--
-- ORDER: columns -> settings rows -> helper functions -> the replaced functions.
-- The whole file is idempotent (add column if not exists, create or replace).
--
-- WHAT IS NOT IN HERE, because someone else applied it and I will not guess at
-- their intent:
--   * public.orders_business (view, 35 columns)
--   * public.stores.is_test (column)
--   * public.store_is_test() (function)
--   * public.settlement_save()  - I never replaced it; its current body is not mine
--   * public.complaint_close(), complaint_reply(), merchant_complaints(),
--     merchant_file_complaint() - created after my work, not mine
--   * app_settings.first_order_percent / first_order_min_subtotal /
--     first_order_max_discount / driver_cash_limit - pre-existing, not mine
--   * app_settings.platform_commission_rate - the ROW pre-existed my work; its
--     current value is 0.050000, written at 02:20 by a settings_save that was
--     not mine (still 5%)
--
-- DEPENDENCY: three functions below read from public.orders_business instead of
-- public.orders. That swap is the test-store change, not the fee work; those
-- three bodies are simply what is running now. A rebuild must create
-- orders_business before this file runs.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- PASS 1 and PASS 2 columns on orders (applied 02:08 and 02:11)
-- pass 1 created service_fee, service_fee_rate and fee_mode with the values
-- ('in_price','on_top'); pass 2 renamed those to ('store','customer'), so the
-- two passes collapse into this one block.
-- ----------------------------------------------------------------------------
alter table public.orders add column if not exists service_fee numeric not null default 0;
alter table public.orders add column if not exists service_fee_rate numeric;
alter table public.orders add column if not exists fee_mode text not null default 'store';

alter table public.orders drop constraint if exists orders_fee_mode_check;
alter table public.orders add constraint orders_fee_mode_check
  check (fee_mode in ('store', 'customer'));

-- ----------------------------------------------------------------------------
-- The one settings row the fee model needs. The rate is the pre-existing
-- platform_commission_rate row, read through service_fee_rate() below.
-- Pass 1 wrote a boolean row service_fee_on_top and pass 2 removed it again;
-- it does not exist on live now, and this line documents that.
-- ----------------------------------------------------------------------------
insert into public.app_settings (key, value, updated_at)
values ('service_fee_payer', 'store', now())
on conflict (key) do nothing;

drop function if exists public.service_fee_on();


-- ----------------------------------------------------------------------------
-- Helper functions. Both created by this worker (service_fee_rate in pass 1,
-- service_fee_payer in pass 2). Bodies read from live.
-- ----------------------------------------------------------------------------

-- service_fee_rate
CREATE OR REPLACE FUNCTION public.service_fee_rate()
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((
    select case when r is null or r < 0 or r > 1 then 0.05 else r end
      from (
        select coalesce(nullif(btrim(value), '')::numeric, 0.05) as r
          from public.app_settings
         where key = 'platform_commission_rate'
      ) s
  ), 0.05)
$function$;

-- service_fee_payer
CREATE OR REPLACE FUNCTION public.service_fee_payer()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((
    select case when lower(btrim(value)) in ('store', 'customer') then lower(btrim(value))
                else 'store' end
      from public.app_settings
     where key = 'service_fee_payer'
  ), 'store')
$function$;


-- ----------------------------------------------------------------------------
-- Admin settings API. Both created by this worker in pass 2; settings_save was
-- rewritten by me in pass 3 (02:12) so the stored rate is rounded to 6 decimals
-- instead of carrying numeric division scale. The body below is the pass 3 one.
-- ----------------------------------------------------------------------------

-- settings_get
CREATE OR REPLACE FUNCTION public.settings_get()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_rate numeric;
  v_payer text;
  v_upd timestamptz;
begin
  if not public.is_platform_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  v_rate := public.service_fee_rate();
  v_payer := public.service_fee_payer();
  select max(updated_at) into v_upd from public.app_settings
   where key in ('platform_commission_rate', 'service_fee_payer');
  return jsonb_build_object(
    'rate', v_rate,
    'rate_percent', round(v_rate * 100, 2),
    'payer', v_payer,
    'payer_label', case v_payer when 'customer' then 'العميل' else 'المتجر' end,
    'payer_note', case v_payer
                    when 'customer' then 'بتتضاف فوق على فاتورة العميل، والمتجر بياخد سعر الأصناف كامل'
                    else 'بتتخصم من فلوس المتجر من إجمالي الطلب' end,
    'updated_at', v_upd);
end
$function$;

-- settings_save
CREATE OR REPLACE FUNCTION public.settings_save(p_percent numeric, p_payer text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_before jsonb;
  v_payer text := lower(btrim(coalesce(p_payer, '')));
begin
  if not public.is_platform_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_percent is null or p_percent < 0 or p_percent > 50 then
    raise exception 'bad_percent' using errcode = '22023';
  end if;
  if v_payer not in ('store', 'customer') then
    raise exception 'bad_payer' using errcode = '22023';
  end if;
  v_before := public.settings_get();
  insert into public.app_settings (key, value, updated_at)
  values ('platform_commission_rate', round(p_percent / 100.0, 6)::text, now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
  insert into public.app_settings (key, value, updated_at)
  values ('service_fee_payer', v_payer, now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
  insert into public.audit_log (actor_id, actor_email, action, target_type, target_id, target_name, detail)
  values (public.current_uid(), auth.email(), 'settings_save', 'settings', 'service_fee', 'رسوم الخدمة',
          jsonb_build_object('before', v_before, 'after', public.settings_get()));
  return public.settings_get();
end
$function$;


-- ----------------------------------------------------------------------------
-- The eight functions this worker replaced, in the order they were replaced.
-- All eight carry the fee logic: fee_mode/service_fee read per order, the
-- customer side adds the fee on top, the store side is the original formula.
-- store_settlement_self, settlements_week_all and admin_report also carry the
-- other worker's orders -> orders_business swap; that part is theirs.
-- ----------------------------------------------------------------------------

-- price_cart
CREATE OR REPLACE FUNCTION public.price_cart(p_store_id text, p_items jsonb, p_lat double precision, p_lng double precision, p_apply_offer boolean, p_coupon text, p_uid uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
  v_service_fee numeric := 0;
  v_payer text := 'store';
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
  v_payer := public.service_fee_payer();
  if v_payer = 'customer' then
    v_service_fee := round(v_subtotal * public.service_fee_rate(), 2);
  end if;
  return jsonb_build_object(
    'subtotal', v_subtotal,
    'delivery_fee', v_fee,
    'discount_amount', v_discount,
    'service_fee', v_service_fee,
    'service_fee_payer', v_payer,
    'total', v_subtotal + v_fee - v_discount + v_service_fee,
    'fee_source', v_source,
    'distance_km', v_distance,
    'tier', v_tier);
end;
$function$;

-- place_order
CREATE OR REPLACE FUNCTION public.place_order(p_store_id text, p_address text, p_payment_method text, p_items jsonb, p_lat double precision DEFAULT NULL::double precision, p_lng double precision DEFAULT NULL::double precision, p_quoted_fee numeric DEFAULT NULL::numeric, p_coupon text DEFAULT NULL::text, p_request_id text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_quoted_total numeric DEFAULT NULL::numeric)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_uid uuid := public.current_uid();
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
  v_phone text;
  v_note text;
  v_pricing jsonb;
  v_discount_source text := 'none';
  v_service_fee numeric := 0;
  v_fee_mode text := 'store';
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_profile from public.profiles where id = v_uid;
  if v_profile.id is null then raise exception 'profile_missing' using errcode = '28000'; end if;
  if v_req is not null then
    select * into v_row from public.orders
     where customer_id = v_uid and request_id = v_req;
    if v_row.id is not null then return v_row; end if;
  end if;
  if p_address is null or length(btrim(p_address)) < 6 then raise exception 'address_too_short'; end if;
  if p_payment_method is null or p_payment_method not in ('cash', 'card') then raise exception 'bad_payment_method'; end if;
  v_phone := nullif(btrim(coalesce(p_phone, '')), '');
  if v_phone is not null and (length(v_phone) < 8 or length(v_phone) > 20) then
    raise exception 'bad_phone';
  end if;
  v_phone := coalesce(v_phone, v_profile.phone, '');
  select * into v_store from public.stores where id = p_store_id and active;
  if v_store.id is null then raise exception 'store_not_found'; end if;
  if coalesce(v_store.auto_hours, false)
     and not public.store_in_hours(v_store.open_time, v_store.close_time, (now() at time zone 'Africa/Cairo')) then
    raise exception 'store_closed';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'empty_cart'; end if;
  for v_item in select * from jsonb_array_elements(p_items) loop
    v_qty := coalesce((v_item ->> 'qty')::int, 0);
    if v_qty < 1 or v_qty > 99 then raise exception 'bad_quantity'; end if;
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
    -- ملاحظة العميل على الصنف (من غير بصل مثلًا)، بتوصل للمطبخ زي ما هي
    v_note := nullif(btrim(coalesce(v_item ->> 'note', '')), '');
    if v_note is not null then
      if length(v_note) > 120 then v_note := left(v_note, 120); end if;
      v_row_item := v_row_item || jsonb_build_object('note', v_note);
    end if;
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
    v_discount_source := 'coupon';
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
  -- عرض أول طلب: بيتحسب على السيرفر، وبس في المسار اللي العميل بيبعت فيه الإجمالي
  if v_discount_source = 'none' and p_quoted_total is not null then
    v_pricing := public.price_cart(p_store_id, p_items, p_lat, p_lng, true, null, v_uid);
    v_discount := coalesce((v_pricing ->> 'discount_amount')::numeric, 0);
    if v_discount > 0 then v_discount_source := 'first_order'; end if;
  end if;
  v_fee_mode := public.service_fee_payer();
  if v_fee_mode = 'customer' then
    v_service_fee := round(v_subtotal * public.service_fee_rate(), 2);
  end if;
  v_total := v_subtotal + v_fee - v_discount + v_service_fee;
  -- ممنوع يتعمل طلب بإجمالي غير اللي العميل شافه
  if p_quoted_total is not null and abs(v_total - p_quoted_total) >= 0.01 then
    raise exception 'total_changed:%', v_total::text;
  end if;
  select u.email into v_email from auth.users u where u.id = v_uid;
  begin
    insert into public.orders (order_number, phone, owner_phone, store_name, store_id, items, subtotal, delivery_fee, total, address, payment_method, status, customer_id, customer_email, distance_km, fee_source, fee_driver_id, customer_lat, customer_lng, coupon_code, discount_amount, request_id, service_fee, service_fee_rate, fee_mode)
    values (nextval('public.orders_number_seq')::text, v_phone, v_store.owner_phone, v_store.name, v_store.id, v_items, v_subtotal, v_fee, v_total, btrim(p_address), p_payment_method, 'new', v_uid, v_email, v_distance, v_fee_source, v_fee_driver, p_lat, p_lng, nullif(btrim(coalesce(p_coupon, '')), ''), v_discount, v_req, v_service_fee,
            case when v_fee_mode = 'customer' then public.service_fee_rate() end, v_fee_mode)
    returning * into v_row;
  exception when unique_violation then
    if v_req is not null then
      select * into v_row from public.orders where customer_id = v_uid and request_id = v_req;
      if v_row.id is not null then return v_row; end if;
    end if;
    -- عميل عنده طلب بالخصم خلاص: الإجمالي بقى غير اللي شافه
    raise exception 'total_changed:%', (v_subtotal + v_fee + v_service_fee)::text;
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
$function$;

-- order_invoice
CREATE OR REPLACE FUNCTION public.order_invoice(p_order_id uuid DEFAULT NULL::uuid, p_invoice_code text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v public.orders;
  v_store public.stores;
  v_customer text;
  v_lines jsonb;
begin
  if p_order_id is not null then
    select * into v from public.orders where id = p_order_id;
  elsif p_invoice_code is not null then
    select * into v from public.orders where invoice_code = upper(btrim(p_invoice_code));
  end if;
  if v.id is null then raise exception 'order_not_found'; end if;

  if not (public.is_platform_admin()
          or (v.customer_id is not null and v.customer_id = public.current_uid())
          or (v.customer_id is null and coalesce(v.phone, '') <> '' and v.phone = public.my_phone())) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  select * into v_store from public.stores where id = v.store_id;
  select nullif(btrim(coalesce(full_name, '')), '') into v_customer
    from public.profiles where id = v.customer_id;

  select coalesce(jsonb_agg(jsonb_build_object(
           'name', it->>'name',
           'variant', nullif(it->>'variant', ''),
           'addons', coalesce(it->'addons', '[]'::jsonb),
           'unit_price', coalesce((it->>'price')::numeric, 0),
           'qty', coalesce((it->>'qty')::int, 1),
           'line_total', coalesce((it->>'price')::numeric, 0) * coalesce((it->>'qty')::int, 1)
         ) order by ord), '[]'::jsonb)
    into v_lines
    from jsonb_array_elements(coalesce(v.items, '[]'::jsonb)) with ordinality as t(it, ord);

  return jsonb_build_object(
    'invoice_code', v.invoice_code,
    'order_number', v.order_number,
    'created_at', v.created_at,
    'created_at_cairo',
      to_char(v.created_at at time zone 'Africa/Cairo', 'DD/MM/YYYY') || ' — ' ||
      to_char(v.created_at at time zone 'Africa/Cairo', 'HH12:MI') || ' ' ||
      case when extract(hour from (v.created_at at time zone 'Africa/Cairo')) < 12
           then 'ص' else 'م' end,
    'status', v.status,
    'payment_method', v.payment_method,
    'store_name', coalesce(v_store.name, v.store_name),
    'store_phone', coalesce(v_store.owner_phone, ''),
    'customer_name', coalesce(v_customer, ''),
    'customer_phone', coalesce(v.phone, ''),
    'lines', v_lines,
    'items_total', coalesce(v.subtotal, 0),
    'service_fee', coalesce(v.service_fee, 0),
    'fee_mode', coalesce(v.fee_mode, 'store'),
    'delivery_fee', coalesce(v.delivery_fee, 0),
    'discount', coalesce(v.discount_amount, 0),
    'total', coalesce(v.total, 0)
  );
end;
$function$;

-- order_split
CREATE OR REPLACE FUNCTION public.order_split(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_order public.orders;
  v_rate numeric;
  v_commission numeric;
  v_driver numeric;
  v_store numeric;
begin
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then raise exception 'order_not_found'; end if;
  if not (public.is_platform_admin() or public.can_manage_store(v_order.store_id)) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select coalesce(nullif(value, '')::numeric, 0.05) into v_rate
    from public.app_settings where key = 'platform_commission_rate';
  if v_rate is null or v_rate < 0 or v_rate > 1 then v_rate := 0.05; end if;

  v_driver := round(coalesce(v_order.delivery_fee, 0), 2);
  if coalesce(v_order.fee_mode, 'store') = 'customer' then
    -- رسوم الخدمة على العميل: المتجر بياخد سعر الأصناف كامل
    v_commission := round(coalesce(v_order.service_fee, 0), 2);
    v_store := round(coalesce(v_order.subtotal, 0), 2);
  else
    v_commission := round(coalesce(v_order.total, 0) * v_rate, 2);
    v_store := round(coalesce(v_order.total, 0) - v_driver - v_commission, 2);
  end if;
  return jsonb_build_object(
    'order_id', v_order.id,
    'order_number', v_order.order_number,
    'status', v_order.status,
    'payment_method', v_order.payment_method,
    'store_id', v_order.store_id,
    'store_name', v_order.store_name,
    'rate', v_rate,
    'items', round(coalesce(v_order.subtotal, 0), 2),
    'delivery', v_driver,
    'discount', round(coalesce(v_order.discount_amount, 0), 2),
    'total', round(coalesce(v_order.total, 0), 2),
    'service_fee', round(coalesce(v_order.service_fee, 0), 2),
    'fee_mode', coalesce(v_order.fee_mode, 'store'),
    'commission', v_commission,
    'store_share', v_store,
    'driver_share', v_driver,
    'platform_share', round(coalesce(v_order.total, 0) - v_store - v_driver, 2)
  );
end;
$function$;

-- settlement_week
CREATE OR REPLACE FUNCTION public.settlement_week(p_store_id text, p_week_start date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_rate numeric; v_from timestamptz; v_to timestamptz;
  v_name text; v_orders int; v_done int; v_sales numeric; v_comm numeric; v_store numeric;
  v_svc numeric; v_disc_absorbed numeric;
  v_row public.store_settlements;
begin
  if not public.is_platform_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select name into v_name from public.stores where id = p_store_id;
  if v_name is null then raise exception 'store_not_found'; end if;
  select coalesce(nullif(value,'')::numeric, 0.05) into v_rate
    from public.app_settings where key = 'platform_commission_rate';
  if v_rate is null or v_rate < 0 or v_rate > 1 then v_rate := 0.05; end if;

  v_from := (p_week_start::timestamp at time zone 'Africa/Cairo');
  v_to := ((p_week_start + 7)::timestamp at time zone 'Africa/Cairo');

  select count(*), count(*) filter (where status = 'done'),
         coalesce(sum(total) filter (where status = 'done'), 0),
         coalesce(sum(case when coalesce(fee_mode,'store') = 'customer' then service_fee
                           else total * v_rate end) filter (where status = 'done'), 0),
         coalesce(sum(case when coalesce(fee_mode,'store') = 'customer' then subtotal
                           else subtotal - coalesce(discount_amount,0) - total * v_rate end) filter (where status = 'done'), 0),
         coalesce(sum(service_fee) filter (where status = 'done'), 0),
         coalesce(sum(discount_amount) filter (where status = 'done' and coalesce(fee_mode,'store') = 'customer'), 0)
    into v_orders, v_done, v_sales, v_comm, v_store, v_svc, v_disc_absorbed
    from public.orders
   where store_id = p_store_id and created_at >= v_from and created_at < v_to;

  select * into v_row from public.store_settlements
   where store_id = p_store_id and week_start = p_week_start;

  return jsonb_build_object(
    'store_id', p_store_id, 'store', v_name,
    'week_start', p_week_start, 'week_end', p_week_start + 6,
    'orders', v_orders, 'done', v_done,
    'sales', round(v_sales, 2), 'commission', round(v_comm, 2),
    'amount_due', round(v_store, 2),
    'service_fees', round(v_svc, 2), 'discounts_absorbed', round(v_disc_absorbed, 2),
    'paid', v_row.id is not null,
    'paid_at', v_row.paid_at, 'note', v_row.note
  );
end;
$function$;

-- store_settlement_self (contains the orders_business swap, which is not mine)
CREATE OR REPLACE FUNCTION public.store_settlement_self(p_store_id text, p_week_start date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_rate numeric; v_from timestamptz; v_to timestamptz;
  v_name text; v_orders int; v_done int; v_sales numeric; v_comm numeric; v_store numeric;
  v_svc numeric; v_disc_absorbed numeric;
  v_row public.store_settlements;
begin
  if not (public.is_platform_admin() or public.can_manage_store(p_store_id)) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select name into v_name from public.stores where id = p_store_id;
  if v_name is null then raise exception 'store_not_found'; end if;
  select coalesce(nullif(value, '')::numeric, 0.05) into v_rate
    from public.app_settings where key = 'platform_commission_rate';
  if v_rate is null or v_rate < 0 or v_rate > 1 then v_rate := 0.05; end if;
  v_from := (p_week_start::timestamp at time zone 'Africa/Cairo');
  v_to := ((p_week_start + 7)::timestamp at time zone 'Africa/Cairo');
  select count(*), count(*) filter (where status = 'done'),
         coalesce(sum(total) filter (where status = 'done'), 0),
         coalesce(sum(case when coalesce(fee_mode,'store') = 'customer' then service_fee
                           else total * v_rate end) filter (where status = 'done'), 0),
         coalesce(sum(case when coalesce(fee_mode,'store') = 'customer' then subtotal
                           else total - coalesce(delivery_fee, 0) - total * v_rate end) filter (where status = 'done'), 0),
         coalesce(sum(service_fee) filter (where status = 'done'), 0),
         coalesce(sum(discount_amount) filter (where status = 'done' and coalesce(fee_mode,'store') = 'customer'), 0)
    into v_orders, v_done, v_sales, v_comm, v_store, v_svc, v_disc_absorbed
    from public.orders_business
   where store_id = p_store_id and created_at >= v_from and created_at < v_to;
  select * into v_row from public.store_settlements
   where store_id = p_store_id and week_start = p_week_start;
  return jsonb_build_object(
    'store_id', p_store_id, 'store', v_name,
    'week_start', p_week_start, 'week_end', p_week_start + 6,
    'orders', v_orders, 'done', v_done,
    'sales', round(v_sales, 2), 'commission', round(v_comm, 2),
    'amount_due', round(v_store, 2),
    'service_fees', round(v_svc, 2), 'discounts_absorbed', round(v_disc_absorbed, 2),
    'paid', v_row.id is not null, 'paid_at', v_row.paid_at, 'note', v_row.note
  );
end;
$function$;

-- settlements_week_all (contains the orders_business swap, which is not mine)
CREATE OR REPLACE FUNCTION public.settlements_week_all(p_week_start date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_rate numeric; v_from timestamptz; v_to timestamptz;
begin
  if not public.is_platform_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select coalesce(nullif(value, '')::numeric, 0.05) into v_rate
    from public.app_settings where key = 'platform_commission_rate';
  if v_rate is null or v_rate < 0 or v_rate > 1 then v_rate := 0.05; end if;
  v_from := (p_week_start::timestamp at time zone 'Africa/Cairo');
  v_to := ((p_week_start + 7)::timestamp at time zone 'Africa/Cairo');
  return coalesce((
    select jsonb_agg(r order by r->>'store')
      from (
        select jsonb_build_object(
          'store_id', s.id, 'store', s.name, 'active', s.active,
          'orders', coalesce(o.orders, 0), 'done', coalesce(o.done, 0),
          'sales', round(coalesce(o.sales, 0), 2),
          'commission', round(coalesce(o.commission, 0), 2),
          'amount_due', round(coalesce(o.amount_due, 0), 2),
          'service_fees', round(coalesce(o.service_fees, 0), 2),
          'paid', st.id is not null, 'paid_at', st.paid_at, 'note', st.note
        ) as r
        from public.stores s
        left join (
          select store_id,
                 count(*) as orders,
                 count(*) filter (where status = 'done') as done,
                 sum(total) filter (where status = 'done') as sales,
                 sum(case when coalesce(fee_mode,'store') = 'customer' then service_fee
                          else total * v_rate end) filter (where status = 'done') as commission,
                 sum(case when coalesce(fee_mode,'store') = 'customer' then subtotal
                          else total - coalesce(delivery_fee, 0) - total * v_rate end) filter (where status = 'done') as amount_due,
                 sum(service_fee) filter (where status = 'done') as service_fees
            from public.orders_business
           where created_at >= v_from and created_at < v_to
           group by store_id
        ) o on o.store_id = s.id
        left join public.store_settlements st
          on st.store_id = s.id and st.week_start = p_week_start
        where coalesce(o.orders, 0) > 0 or st.id is not null
      ) x
  ), '[]'::jsonb);
end;
$function$;

-- admin_report (contains the orders_business swap, which is not mine)
CREATE OR REPLACE FUNCTION public.admin_report(p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_rate numeric;
  v_orders int; v_done int; v_cancelled int; v_open int;
  v_sales numeric; v_store numeric; v_driver numeric; v_platform numeric; v_svc numeric;
  v_by_day jsonb; v_by_store jsonb;
begin
  if not public.is_platform_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to <= p_from then
    raise exception 'bad_range' using errcode = '22023';
  end if;

  select coalesce(nullif(value, '')::numeric, 0.05) into v_rate
    from public.app_settings where key = 'platform_commission_rate';
  if v_rate is null or v_rate < 0 or v_rate > 1 then v_rate := 0.05; end if;

  select count(*),
         count(*) filter (where status = 'done'),
         count(*) filter (where status = 'cancelled'),
         count(*) filter (where status not in ('done','cancelled')),
         coalesce(sum(total) filter (where status = 'done'), 0),
         coalesce(sum(case when coalesce(fee_mode,'store') = 'customer' then subtotal
                           else subtotal - coalesce(discount_amount,0) - total * v_rate end) filter (where status = 'done'), 0),
         coalesce(sum(delivery_fee) filter (where status = 'done'), 0),
         coalesce(sum(case when coalesce(fee_mode,'store') = 'customer' then service_fee
                           else total * v_rate end) filter (where status = 'done'), 0),
         coalesce(sum(service_fee) filter (where status = 'done'), 0)
    into v_orders, v_done, v_cancelled, v_open, v_sales, v_store, v_driver, v_platform, v_svc
    from public.orders_business
   where created_at >= p_from and created_at < p_to;

  select coalesce(jsonb_agg(row_json order by day), '[]'::jsonb) into v_by_day
    from (
      select (created_at at time zone 'Africa/Cairo')::date as day,
             jsonb_build_object(
               'day', to_char((created_at at time zone 'Africa/Cairo')::date, 'YYYY-MM-DD'),
               'orders', count(*),
               'done', count(*) filter (where status = 'done'),
               'sales', coalesce(sum(total) filter (where status = 'done'), 0)
             ) as row_json
        from public.orders_business
       where created_at >= p_from and created_at < p_to
       group by 1
    ) d;

  select coalesce(jsonb_agg(row_json order by ord desc, sold desc, name), '[]'::jsonb) into v_by_store
    from (
      select store_name as name,
             count(*) as ord,
             coalesce(sum(total) filter (where status = 'done'), 0) as sold,
             jsonb_build_object(
               'store', coalesce(nullif(store_name, ''), 'متجر بدون اسم'),
               'orders', count(*),
               'sales', coalesce(sum(total) filter (where status = 'done'), 0),
               'commission', round(coalesce(sum(case when coalesce(fee_mode,'store') = 'customer' then service_fee
                                                      else total * v_rate end) filter (where status = 'done'), 0), 2)
             ) as row_json
        from public.orders_business
       where created_at >= p_from and created_at < p_to and status <> 'cancelled'
       group by 1
       order by 2 desc, 3 desc, 1
       limit 10
    ) s;

  return jsonb_build_object(
    'from', p_from, 'to', p_to, 'rate', v_rate,
    'orders', v_orders, 'done', v_done, 'cancelled', v_cancelled, 'open', v_open,
    'sales', v_sales,
    'commission', round(v_platform, 2),
    'store_share', round(v_store, 2),
    'driver_share', round(v_driver, 2),
    'platform_share', round(v_platform, 2),
    'service_fees', round(v_svc, 2),
    'by_day', v_by_day,
    'by_store', v_by_store
  );
end;
$function$;
