-- Merchant replies to customer complaints. Additive: the complaints table and its
-- policies are untouched; replies live in their own table with no update or delete
-- policy, so a reply cannot be edited away.
create table if not exists public.complaint_replies (
  id uuid primary key default gen_random_uuid(),
  complaint_id uuid not null references public.complaints(id) on delete cascade,
  author_id uuid,
  author_role text not null check (author_role in ('merchant','admin')),
  body text not null,
  created_at timestamp with time zone not null default now()
);
create index if not exists complaint_replies_complaint_idx on public.complaint_replies (complaint_id, created_at);
alter table public.complaint_replies enable row level security;
drop policy if exists complaint_replies_read on public.complaint_replies;
create policy complaint_replies_read on public.complaint_replies
  for select to authenticated using (
    public.is_platform_admin() or exists (
      select 1 from public.complaints c join public.stores s on s.id = c.store_id
      where c.id = complaint_id
        and ((s.owner_id = public.current_uid())
             or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = public.my_phone()))
    )
  );
revoke all on public.complaint_replies from anon;
grant select on public.complaint_replies to authenticated;

-- The merchant's complaint inbox: only complaints on stores they own.
create or replace function public.merchant_complaints()
returns jsonb
language plpgsql
stable security definer
set search_path to ''
as $function$
declare
  v_uid uuid := public.current_uid();
  v_phone text := public.my_phone();
  v_out jsonb;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not exists (
    select 1 from public.stores s
    where s.owner_id = v_uid
       or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = v_phone)
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(t.row order by t.created_at desc), '[]'::jsonb) into v_out
  from (
    select c.created_at,
           jsonb_build_object(
             'id', c.id,
             'order_number', o.order_number,
             'customer_name', coalesce(nullif(btrim(coalesce(p.full_name,'')), ''), c.customer_phone),
             'state', c.state,
             'subject', c.subject,
             'body', c.body,
             'note', c.note,
             'created_at', c.created_at,
             'replies', coalesce((
                select jsonb_agg(jsonb_build_object(
                         'id', r.id, 'author_role', r.author_role, 'body', r.body, 'created_at', r.created_at
                       ) order by r.created_at)
                from public.complaint_replies r where r.complaint_id = c.id), '[]'::jsonb)
           ) as row
    from public.complaints c
    join public.stores s on s.id = c.store_id
    left join public.orders o on o.id = c.order_id
    left join public.profiles p on p.id = c.customer_id
    where s.owner_id = v_uid
       or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = v_phone)
  ) t;
  return v_out;
end;
$function$;

create or replace function public.complaint_reply(p_id uuid, p_body text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid uuid := public.current_uid();
  v_admin boolean := public.is_platform_admin();
  v_phone text := public.my_phone();
  v_body text := nullif(btrim(coalesce(p_body, '')), '');
  v_complaint public.complaints;
  v_state text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_complaint from public.complaints c where c.id = p_id;
  if v_complaint.id is null then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if not v_admin and not exists (
    select 1 from public.stores s
    where s.id = v_complaint.store_id
      and ((s.owner_id = v_uid) or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = v_phone))
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if v_body is null then raise exception 'empty_reply' using errcode = '22023'; end if;
  if length(v_body) > 1000 then raise exception 'reply_too_long' using errcode = '22023'; end if;
  insert into public.complaint_replies (complaint_id, author_id, author_role, body)
  values (p_id, v_uid, case when v_admin then 'admin' else 'merchant' end, v_body);
  update public.complaints c set state = 'in_progress', updated_at = now()
   where c.id = p_id and c.state = 'new';
  select state into v_state from public.complaints c where c.id = p_id;
  return jsonb_build_object('ok', true, 'state', v_state);
end;
$function$;

create or replace function public.complaint_close(p_id uuid, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid uuid := public.current_uid();
  v_admin boolean := public.is_platform_admin();
  v_phone text := public.my_phone();
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_complaint public.complaints;
  v_state text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_complaint from public.complaints c where c.id = p_id;
  if v_complaint.id is null then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if not v_admin and not exists (
    select 1 from public.stores s
    where s.id = v_complaint.store_id
      and ((s.owner_id = v_uid) or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = v_phone))
  ) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  update public.complaints c
     set state = 'resolved',
         note = coalesce(v_note, c.note),
         updated_at = now()
   where c.id = p_id;
  select state into v_state from public.complaints c where c.id = p_id;
  return jsonb_build_object('ok', true, 'state', v_state);
end;
$function$;

revoke all on function public.merchant_complaints() from public, anon;
revoke all on function public.complaint_reply(uuid, text) from public, anon;
revoke all on function public.complaint_close(uuid, text) from public, anon;
grant execute on function public.merchant_complaints() to authenticated, service_role;
grant execute on function public.complaint_reply(uuid, text) to authenticated, service_role;
grant execute on function public.complaint_close(uuid, text) to authenticated, service_role;
