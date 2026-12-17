-- محادثة بين العميل والمندوب على الطلب نفسه.
--
-- الهدف مش إننا نوفر دردشة وخلاص: الهدف إن أي طرف ميشوفش رقم التاني.
-- الطلب بيخزّن رقم العميل في orders.phone عشان المندوب يتصل، والمحادثة دي
-- بديل بيوصّل نفس الكلام من غير ما الرقم يبان لحد.

create table if not exists public.order_messages (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  constraint order_messages_body_len check (length(btrim(body)) between 1 and 500)
);

create index if not exists order_messages_order_idx
  on public.order_messages (order_id, created_at);

alter table public.order_messages enable row level security;

-- القراءة لطرفي الطلب بس: العميل صاحبه، والمندوب اللي مستلمه.
drop policy if exists order_messages_read on public.order_messages;
create policy order_messages_read on public.order_messages
  for select to authenticated
  using (
    exists (
      select 1 from public.orders o
      where o.id = order_messages.order_id
        and (o.customer_id = public.current_uid() or o.driver_id = public.current_uid())
    )
  );

-- مفيش كتابة مباشرة على الجدول: كله من الدالة اللي بتتحقق من الطلب.
revoke insert, update, delete on public.order_messages from authenticated;
revoke insert, update, delete on public.order_messages from anon;
grant select on public.order_messages to authenticated;

create or replace function public.send_order_message(p_order_id uuid, p_body text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := public.current_uid();
  v_order public.orders;
  v_row public.order_messages;
  v_body text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_body := nullif(btrim(coalesce(p_body, '')), '');
  if v_body is null then raise exception 'empty_message'; end if;
  if length(v_body) > 500 then raise exception 'message_too_long'; end if;
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then raise exception 'order_not_found'; end if;
  if v_order.customer_id is distinct from v_uid and v_order.driver_id is distinct from v_uid then
    raise exception 'not_your_order';
  end if;
  if v_order.status not in ('new', 'prep', 'way', 'done') then
    raise exception 'chat_closed:%', v_order.status;
  end if;
  insert into public.order_messages (order_id, sender_id, body)
  values (p_order_id, v_uid, v_body)
  returning * into v_row;
  return jsonb_build_object('ok', true, 'id', v_row.id, 'created_at', v_row.created_at);
end
$fn$;

create or replace function public.order_messages_list(p_order_id uuid)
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
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then raise exception 'order_not_found'; end if;
  if v_order.customer_id is distinct from v_uid and v_order.driver_id is distinct from v_uid then
    raise exception 'not_your_order';
  end if;
  return jsonb_build_object(
    'driver_assigned', v_order.driver_id is not null,
    'status', v_order.status,
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', m.id,
        'body', m.body,
        'from_me', m.sender_id = v_uid,
        'at', m.created_at
      ) order by m.created_at)
      from public.order_messages m where m.order_id = p_order_id
    ), '[]'::jsonb)
  );
end
$fn$;

grant execute on function public.send_order_message(uuid, text) to authenticated;
grant execute on function public.order_messages_list(uuid) to authenticated;
