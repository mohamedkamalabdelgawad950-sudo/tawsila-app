-- Rule from the owner: a customer can cancel only while the order is still new.
drop function if exists public.cancel_order(uuid, text);

create or replace function public.cancel_order(p_order_id uuid, p_reason text default null)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_order public.orders;
  v_uid uuid := auth.uid();
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then raise exception 'order_not_found'; end if;
  if v_order.customer_id is distinct from v_uid then raise exception 'not_your_order'; end if;
  -- بعد ما المتجر يقبل الطلب، الإلغاء من التطبيق ممنوع
  if v_order.status <> 'new' then
    raise exception 'too_late:%', v_order.status;
  end if;
  update public.orders
     set status = 'cancelled',
         cancel_reason = v_reason
   where id = p_order_id and status = 'new'
   returning * into v_order;
  if v_order.id is null then raise exception 'too_late:racing'; end if;
  return jsonb_build_object('ok', true, 'status', v_order.status, 'reason', coalesce(v_reason, ''));
end;
$fn$;
