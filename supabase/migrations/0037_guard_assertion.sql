-- Two hardenings for the verified-caller guard that 0034 spliced into place_order.
--
-- The guard is a one-time text splice, not an invariant: any later migration that does
-- create or replace on place_order from a body without the check removes it silently.
-- 1) the splice is repeated here with the hardened lookup, and this block is the template
--    any future rewrite of place_order must copy;
-- 2) public.assert_place_order_guard() makes the invariant assertable on demand, and it is
--    called at the end of this migration so it is exercised at least once.
do $$
declare
  v_count int;
  v_def text;
  v_new text;
  v_anchor text := 'if v_uid is null then raise exception ''not_authenticated'' using errcode = ''28000''; end if;';
begin
  select count(*) into v_count
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'place_order';
  if v_count <> 1 then
    raise exception 'expected exactly one place_order, found %', v_count;
  end if;
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'place_order'
   order by p.oid limit 1;
  -- «متطبّق قبل كده» بقى بيدور على نداء الدالة نفسه، مش على كلمة ممكن تيجي في تعليق.
  if position('public.caller_email_verified()' in v_def) > 0 then return; end if;
  v_new := replace(v_def, v_anchor,
    v_anchor || chr(10) ||
    '  if not public.caller_email_verified() then raise exception ''email_not_verified'' using errcode = ''28000''; end if;');
  if v_new = v_def then
    raise exception 'anchor not found in place_order, refusing to guess';
  end if;
  execute v_new;
end $$;

create or replace function public.assert_place_order_guard()
returns void
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_def text;
begin
  if not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'caller_email_verified'
  ) then
    raise exception 'caller_email_verified() is missing';
  end if;
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'place_order'
   order by p.oid limit 1;
  if v_def is null then
    raise exception 'place_order is missing';
  end if;
  if position('public.caller_email_verified()' in v_def) = 0 then
    raise exception 'place_order lost its verified-caller guard; see migration 0034 and 0037';
  end if;
end;
$function$;

revoke all on function public.assert_place_order_guard() from public, anon;
grant execute on function public.assert_place_order_guard() to authenticated, service_role;

comment on function public.place_order(p_store_id text, p_address text, p_payment_method text, p_items jsonb, p_lat double precision, p_lng double precision, p_quoted_fee numeric, p_coupon text, p_request_id text, p_phone text, p_quoted_total numeric) is
'الطلب بيمر من هنا وبس. فيه حارس إلزامي في أول الدالة: caller_email_verified() '
'(اتضاف في 0034، واتأمّن في 0037). أي إعادة كتابة للدالة لازم تنقل السطر ده معاها، '
'وإلا كل حساب غير مؤكد هيقدر يطلب.';

-- تعليق على الدالة اتضاف على live بالإيد وقت 0034 ومكنش في أي ملف؛ اتسجل هنا
-- عشان النسخة اللي تتبني من الملفات تبقى مطابقة للي شغّال.
comment on function public.caller_email_verified() is
  'true when the caller JWT says the email is verified: Firebase email_verified claim, else auth.users.email_confirmed_at';

select public.assert_place_order_guard();
