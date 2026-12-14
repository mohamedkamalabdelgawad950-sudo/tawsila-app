-- RECONSTRUCTED FROM THE LIVE CATALOGUE. Not anyone's intent: what is running on live
-- right now, dumped with pg_dump and pg_get_functiondef, because no handover file covers
-- it. Covers the orders_business view, stores.is_test, store_is_test() and
-- settlement_save(). The other side's complete fee-model file follows in 0030.

alter table public.stores add column if not exists is_test boolean not null default false;

CREATE OR REPLACE FUNCTION public.settlement_save(p_store_id text, p_week_start date, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v jsonb; v_id uuid;
begin
  if not public.is_platform_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if public.store_is_test(p_store_id) then
    raise exception 'test_store' using errcode = '22023';
  end if;
  v := public.settlement_week(p_store_id, p_week_start);
  insert into public.store_settlements
    (store_id, week_start, week_end, orders, sales, commission, amount_due, status, paid_at, note, updated_at)
  values (p_store_id, p_week_start, p_week_start + 6,
          (v->>'orders')::int, (v->>'sales')::numeric, (v->>'commission')::numeric,
          (v->>'amount_due')::numeric, 'paid', now(), p_note, now())
  on conflict (store_id, week_start) do update
    set orders = excluded.orders, sales = excluded.sales, commission = excluded.commission,
        amount_due = excluded.amount_due, status = 'paid', paid_at = now(),
        note = coalesce(excluded.note, public.store_settlements.note), updated_at = now()
  returning id into v_id;
  insert into public.audit_log (actor_id, actor_email, action, target_type, target_id, target_name, detail)
  values (public.current_uid(), auth.email(), 'settlement_paid', 'store', p_store_id,
          v->>'store', jsonb_build_object('week_start', p_week_start, 'amount_due', v->'amount_due', 'note', p_note));
  return public.settlement_week(p_store_id, p_week_start) || jsonb_build_object('id', v_id);
end;
$function$
;
CREATE OR REPLACE FUNCTION public.store_is_test(p_store_id text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select is_test from public.stores where id = p_store_id), false)
$function$
;

CREATE OR REPLACE VIEW public.orders_business AS
 SELECT id,
    order_number,
    phone,
    store_name,
    items,
    subtotal,
    delivery_fee,
    total,
    address,
    payment_method,
    status,
    created_at,
    owner_phone,
    customer_id,
    store_id,
    customer_email,
    distance_km,
    fee_source,
    driver_id,
    taken_at,
    fee_driver_id,
    customer_lat,
    customer_lng,
    coupon_code,
    discount_amount,
    request_id,
    rejection_reason,
    driver_cancel_reason,
    driver_cancelled_at,
    driver_cancel_note,
    cancel_reason,
    invoice_code,
    service_fee,
    service_fee_rate,
    fee_mode
   FROM public.orders o
  WHERE (NOT public.store_is_test(store_id));
