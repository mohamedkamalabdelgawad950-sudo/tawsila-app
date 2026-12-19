-- Item 9 (أول جزء): وقت التوصيل اللي العميل بيطلبه.
--
-- إضافي بالكامل: العمود nullable، والباراميتر الجديد في place_order له
-- default، فكل نداء قديم بيفضل شغال زي ما هو. مفيش أي تغيير في حساب
-- الأسعار ولا في مسار الكوبون ولا في عرض أول طلب.
--
-- الدالة نفسها مش معاد كتابتها هنا بالإيد: السكربت بيقرا التعريف اللي
-- شغال على الداتابيز دلوقتي (pg_get_functiondef)، بيضيف الباراميتر
-- والخطوتين بتوع الحفظ، وبيعيد تنفيذه. كده التعريف اللي بيتنشر هو نفسه
-- اللي شغال، مفيش نسخة قديمة بتتحط مكان نسخة أحدث.

alter table public.orders add column if not exists requested_for timestamptz;

comment on column public.orders.requested_for is
  'الوقت اللي العميل طلب التوصيل فيه. فاضي = في أقرب وقت ممكن.';

do $mig$
declare
  v_def text;
  v_new text;
  v_sig_old text := 'p_quoted_total numeric DEFAULT NULL::numeric)';
  v_sig_new text := 'p_quoted_total numeric DEFAULT NULL::numeric, '
                    'p_requested_for timestamp with time zone DEFAULT NULL::timestamp with time zone)';
  v_anchor text := 'returning * into v_row;';
  v_add text;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'place_order'
   order by p.oid desc
   limit 1;

  if v_def is null then
    raise exception 'place_order not found';
  end if;

  -- لو اتنفذ قبل كده، مفيش حاجة نعملها.
  if position('p_requested_for' in v_def) > 0 then
    raise notice 'place_order already takes p_requested_for';
    return;
  end if;

  if position(v_sig_old in v_def) = 0 then
    raise exception 'place_order signature anchor not found';
  end if;
  if position(v_anchor in v_def) = 0 then
    raise exception 'place_order insert anchor not found';
  end if;

  v_add := v_anchor || chr(10) ||
           '  -- وقت التوصيل المطلوب: بيتحفظ على نفس الطلب وفي نفس المعاملة.' || chr(10) ||
           '  if p_requested_for is not null then' || chr(10) ||
           '    update public.orders set requested_for = p_requested_for where id = v_row.id;' || chr(10) ||
           '    v_row.requested_for := p_requested_for;' || chr(10) ||
           '  end if;';

  v_new := replace(v_def, v_sig_old, v_sig_new);
  v_new := replace(v_new, v_anchor, v_add);

  execute v_new;
  raise notice 'place_order now takes p_requested_for';
end
$mig$;

-- النسخة القديمة (من غير p_requested_for) لازم تتشال، وإلا يبقى فيه
-- اتنين place_order والنداء اللي بيبعت الباراميترات القديمة بس بيبقى
-- ملتبس على PostgREST. الجديدة فيها default، فالنداءات القديمة بتشتغل
-- عليها عادي.
drop function if exists public.place_order(
  text, text, text, jsonb, double precision, double precision,
  numeric, text, text, text, numeric);
