-- cannot_deliver gains a free-text note column for "سبب تاني".
alter table public.orders add column if not exists driver_cancel_note text;

drop function if exists public.cannot_deliver(uuid, text);

create or replace function public.cannot_deliver(p_order_id uuid, p_reason text, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_order public.orders;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then return jsonb_build_object('ok', false, 'reason', 'order_not_found'); end if;
  if v_order.driver_id is distinct from v_uid then return jsonb_build_object('ok', false, 'reason', 'not_your_order'); end if;
  if v_order.status not in ('prep', 'way') then return jsonb_build_object('ok', false, 'reason', 'bad_status'); end if;
  update public.orders
     set driver_id = null,
         taken_at = null,
         status = 'prep',
         driver_cancel_reason = coalesce(v_reason, 'بدون سبب'),
         driver_cancel_note = v_note,
         driver_cancelled_at = now()
   where id = p_order_id and driver_id = v_uid and status in ('prep', 'way');
  if not found then return jsonb_build_object('ok', false, 'reason', 'bad_status'); end if;
  insert into public.order_events (order_id, status, happened_at)
  values (p_order_id, 'driver_cannot_deliver', now());
  perform net.http_post(
    url := 'https://uxgwwgxozrrivaoyrsuq.supabase.co/functions/v1/push-order',
    body := jsonb_build_object('order_id', p_order_id, 'event', 'driver_cancelled',
                               'reason', coalesce(v_reason, ''), 'note', coalesce(v_note, '')),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-secret', 'o-19qaRaHGmcxm0MIK2CwcZi3g8nxw5V'),
    timeout_milliseconds := 5000
  );
  return jsonb_build_object('ok', true, 'status', 'prep', 'reason', coalesce(v_reason, ''), 'note', coalesce(v_note, ''));
end;
$fn$;
revoke all on function public.cannot_deliver(uuid, text, text) from public, anon;
grant execute on function public.cannot_deliver(uuid, text, text) to authenticated;
