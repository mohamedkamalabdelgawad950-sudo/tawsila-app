-- بحث أسماء الأصناف على السيرفر، بدل ما التطبيق ينزّل الكتالوج كله على
-- الموبايل عشان يبحث فيه محليًا.

-- نفس تنظيف النص اللي في lib/search.dart: توحيد الألف والياء والتاء المربوطة
-- وتصغير الحروف، عشان «كشرى» تلاقي «كشري» و«ارز» تلاقي «أرز».
create or replace function public.normalize_arabic(p_text text)
returns text
language sql
immutable
parallel safe
as $$
  select translate(lower(btrim(coalesce(p_text, ''))), 'أإآىة', 'ااايه')
$$;

-- فهرس trigram على الاسم المنظّف: البحث بجزء من الكلمة يبقى فهرس، مش مسح
-- كامل لـ 120 ألف صف مع كل حرف بيكتبه العميل.
create extension if not exists pg_trgm with schema extensions;

do $$
declare ext_schema text;
begin
  select n.nspname into ext_schema
  from pg_extension e join pg_namespace n on n.oid = e.extnamespace
  where e.extname = 'pg_trgm';
  execute format(
    'create index if not exists menu_items_name_trgm_idx '
    'on public.menu_items using gin (public.normalize_arabic(name) %I.gin_trgm_ops) '
    'where available', ext_schema);
end $$;

-- بيرجّع صف لكل متجر فيه صنف متاح اسمه فيه البحث، وعدد الأصناف المطابقة.
-- ده اللي شاشة الرئيسية بتحتاجه بالظبط: تعرف أي متاجر تفضل ظاهرة.
-- البحث نفسه بيتبني كـ literal جوه EXECUTE عشان الـ planner يقدر يستخدم
-- فهرس الـ trigram (لو جاله parameter مش هيعرف يستخرجه).
create or replace function public.search_menu_items(p_query text)
returns table (store_id text, matches integer)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  needle text := public.normalize_arabic(p_query);
  pat text;
begin
  if needle = '' then
    return;
  end if;
  pat := '%' || replace(replace(replace(needle, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  return query execute format($q$
    select m.store_id, count(*)::integer as matches
    from public.menu_items m
    where m.available
      and public.normalize_arabic(m.name) like %L
      and exists (select 1 from public.stores s where s.id = m.store_id and s.active)
    group by m.store_id
  $q$, pat);
end;
$$;

revoke all on function public.search_menu_items(text) from public;
grant execute on function public.search_menu_items(text) to anon, authenticated;

-- عشان PostgREST يشوف الدالة الجديدة من غير ما نعمل restart
notify pgrst, 'reload schema';
