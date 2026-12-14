-- Driver side: cannot_deliver + driver ratings (also serves item 15).

alter table public.orders add column if not exists driver_cancel_reason text;
alter table public.orders add column if not exists driver_cancelled_at timestamptz;

create or replace function public.cannot_deliver(p_order_id uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_order public.orders;
  v_reason text := nullif(btrim(coalesce(p_reason, '')), '');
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
         driver_cancelled_at = now()
   where id = p_order_id and driver_id = v_uid and status in ('prep', 'way');
  if not found then return jsonb_build_object('ok', false, 'reason', 'bad_status'); end if;
  insert into public.order_events (order_id, status, happened_at)
  values (p_order_id, 'driver_cannot_deliver', now());
  perform net.http_post(
    url := 'https://uxgwwgxozrrivaoyrsuq.supabase.co/functions/v1/push-order',
    body := jsonb_build_object('order_id', p_order_id, 'event', 'driver_cancelled', 'reason', coalesce(v_reason, '')),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-secret', 'o-19qaRaHGmcxm0MIK2CwcZi3g8nxw5V'),
    timeout_milliseconds := 5000
  );
  return jsonb_build_object('ok', true, 'status', 'prep', 'reason', coalesce(v_reason, ''));
end;
$fn$;
revoke all on function public.cannot_deliver(uuid, text) from public, anon;
grant execute on function public.cannot_deliver(uuid, text) to authenticated;

-- تقييم المندوب بعد التسليم (منفصل عن تقييم المتجر)
create table if not exists public.driver_ratings (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  driver_id uuid not null references public.profiles(id) on delete cascade,
  customer_id uuid not null references public.profiles(id) on delete cascade,
  stars integer not null check (stars between 1 and 5),
  comment text,
  created_at timestamptz not null default now()
);
create unique index if not exists driver_ratings_order_key on public.driver_ratings (order_id);
create index if not exists driver_ratings_driver_idx on public.driver_ratings (driver_id, created_at desc);
alter table public.driver_ratings enable row level security;
revoke all on table public.driver_ratings from anon, authenticated;
grant select on table public.driver_ratings to authenticated;
drop policy if exists driver_ratings_read_own on public.driver_ratings;
create policy driver_ratings_read_own on public.driver_ratings
  for select to authenticated
  using (driver_id = auth.uid() or customer_id = auth.uid());

create or replace function public.rate_driver(p_order_id uuid, p_stars integer, p_comment text default null)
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
  if p_stars is null or p_stars < 1 or p_stars > 5 then raise exception 'bad_stars'; end if;
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then raise exception 'order_not_found'; end if;
  if v_order.customer_id is distinct from v_uid then raise exception 'not_your_order'; end if;
  if v_order.status <> 'done' then raise exception 'not_delivered:%', v_order.status; end if;
  if v_order.driver_id is null then raise exception 'no_driver'; end if;
  if exists (select 1 from public.driver_ratings r where r.order_id = p_order_id) then
    raise exception 'already_rated';
  end if;
  insert into public.driver_ratings (order_id, driver_id, customer_id, stars, comment)
  values (p_order_id, v_order.driver_id, v_uid, p_stars, nullif(btrim(coalesce(p_comment, '')), ''));
  return jsonb_build_object('ok', true, 'stars', p_stars);
end;
$fn$;
revoke all on function public.rate_driver(uuid, integer, text) from public, anon;
grant execute on function public.rate_driver(uuid, integer, text) to authenticated;

create or replace function public.driver_rating()
returns jsonb
language sql
stable security definer
set search_path to ''
as $$
  select jsonb_build_object(
    'average', coalesce(round(avg(r.stars)::numeric, 2), 0),
    'count', count(*))
  from public.driver_ratings r
  where r.driver_id = auth.uid();
$$;
revoke all on function public.driver_rating() from public, anon;
grant execute on function public.driver_rating() to authenticated;
