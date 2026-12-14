-- A merchant can complain to the platform about a customer or an order. Existing rows and
-- the customer path are unchanged: filed_by defaults to 'customer'.
alter table public.complaints add column if not exists filed_by text not null default 'customer';
alter table public.complaints drop constraint if exists complaints_filed_by_check;
alter table public.complaints add constraint complaints_filed_by_check check (filed_by in ('customer','merchant'));

create or replace function public.merchant_file_complaint(
  p_order_id uuid default null,
  p_customer_id uuid default null,
  p_subject text default null,
  p_body text default null
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid uuid := public.current_uid();
  v_phone text := public.my_phone();
  v_order public.orders;
  v_store text;
  v_customer uuid;
  v_count int;
  v_subject text := nullif(btrim(coalesce(p_subject, '')), '');
  v_body text := nullif(btrim(coalesce(p_body, '')), '');
  v_id uuid;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if v_subject is null then raise exception 'empty_subject' using errcode = '22023'; end if;

  if p_order_id is not null then
    select * into v_order from public.orders o where o.id = p_order_id;
    if v_order.id is null then return jsonb_build_object('ok', false, 'reason', 'order_not_found'); end if;
    if not exists (
      select 1 from public.stores s
      where s.id = v_order.store_id
        and ((s.owner_id = v_uid) or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = v_phone))
    ) then
      raise exception 'not_allowed' using errcode = '42501';
    end if;
    v_store := v_order.store_id;
    v_customer := coalesce(p_customer_id, v_order.customer_id);
  else
    if p_customer_id is null then raise exception 'customer_required' using errcode = '22023'; end if;
    select count(*), min(s.id) into v_count, v_store
      from public.stores s
     where (s.owner_id = v_uid) or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = v_phone);
    if v_count = 0 then raise exception 'not_allowed' using errcode = '42501'; end if;
    if v_count > 1 then raise exception 'store_required' using errcode = '22023'; end if;
    v_customer := p_customer_id;
  end if;

  insert into public.complaints (customer_id, customer_phone, order_id, store_id, subject, body, state, filed_by)
  values (v_customer,
          (select p.phone from public.profiles p where p.id = v_customer),
          p_order_id, v_store, v_subject, v_body, 'new', 'merchant')
  returning id into v_id;

  return jsonb_build_object('ok', true, 'id', v_id, 'filed_by', 'merchant', 'store_id', v_store);
end;
$function$;

-- The merchant inbox also reports which side filed each complaint.
CREATE OR REPLACE FUNCTION public.merchant_complaints()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare v_uid uuid := public.current_uid(); v_phone text := public.my_phone(); v_out jsonb; begin if v_uid is null then raise exception 'not_authenticated' using errcode='28000'; end if; if not exists (select 1 from public.stores s where s.owner_id=v_uid or (s.owner_id is null and coalesce(s.owner_phone,'')<>'' and s.owner_phone=v_phone)) then raise exception 'not_allowed' using errcode='42501'; end if; select coalesce(jsonb_agg(t.row order by t.created_at desc),'[]'::jsonb) into v_out from (select c.created_at, jsonb_build_object('id',c.id,'order_number',o.order_number,'customer_name',coalesce(nullif(btrim(coalesce(p.full_name,'')),''),c.customer_phone),'state',c.state,'subject',c.subject,'body',c.body,'note',c.note,'filed_by',c.filed_by,'created_at',c.created_at,'replies',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'author_role',r.author_role,'body',r.body,'created_at',r.created_at) order by r.created_at) from public.complaint_replies r where r.complaint_id=c.id),'[]'::jsonb)) as row from public.complaints c join public.stores s on s.id=c.store_id left join public.orders o on o.id=c.order_id left join public.profiles p on p.id=c.customer_id where s.owner_id=v_uid or (s.owner_id is null and coalesce(s.owner_phone,'')<>'' and s.owner_phone=v_phone)) t; return v_out; end; $function$
;

revoke all on function public.merchant_file_complaint(uuid, uuid, text, text) from public, anon;
grant execute on function public.merchant_file_complaint(uuid, uuid, text, text) to authenticated, service_role;
