-- Phase 0 of the identity migration: infrastructure only, no policy changes,
-- no behaviour change. current_uid() returns auth.uid() today.

alter table public.profiles add column if not exists auth_uid text;
create unique index if not exists profiles_auth_uid_key
  on public.profiles (auth_uid) where auth_uid is not null;

-- الحسابات الموجودة: معرّفها في Supabase Auth هو نفس profiles.id
update public.profiles p
   set auth_uid = u.id::text
  from auth.users u
 where u.id = p.id and p.auth_uid is null;

-- الباب الواحد اللي كل حاجة هتسأل منه "مين اللي بينادي".
-- النهارده بيرجّع auth.uid() زي الأول، وبعد التحويل هيرجّع البروفايل من الـsub.
create or replace function public.current_uid()
returns uuid
language sql
stable security definer
set search_path to ''
as $$
  select coalesce(
    auth.uid(),
    (select p.id from public.profiles p
      where p.auth_uid = coalesce(auth.jwt() ->> 'sub', '') limit 1)
  );
$$;
grant execute on function public.current_uid() to anon, authenticated;

-- البروفايل بيتعمل من التطبيق بعد التسجيل، عشان يشتغل مع أي مزوّد هوية.
create or replace function public.register_profile(p_full_name text default null, p_phone text default null)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_sub text := coalesce(auth.uid()::text, nullif(auth.jwt() ->> 'sub', ''));
  v_uid uuid := auth.uid();
  v_profile public.profiles;
  v_phone text := nullif(btrim(coalesce(p_phone, '')), '');
  v_name text := nullif(btrim(coalesce(p_full_name, '')), '');
begin
  if v_sub is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if length(coalesce(v_phone, '')) > 20 then raise exception 'bad_phone'; end if;
  -- رقم مستخدم في حساب تاني ميتمسحش من حد
  if v_phone is not null and exists (
    select 1 from public.profiles p where p.phone = v_phone and p.auth_uid is distinct from v_sub
  ) then
    v_phone := null;
  end if;

  select * into v_profile from public.profiles p where p.auth_uid = v_sub;
  if v_profile.id is not null then
    if v_name is not null and coalesce(v_profile.full_name, '') = '' then
      update public.profiles set full_name = v_name, updated_at = now() where id = v_profile.id;
      select * into v_profile from public.profiles p where p.id = v_profile.id;
    end if;
    return jsonb_build_object('ok', true, 'created', false, 'id', v_profile.id, 'role', v_profile.role);
  end if;

  if v_uid is not null then
    select * into v_profile from public.profiles p where p.id = v_uid;
    if v_profile.id is not null then
      update public.profiles set auth_uid = v_sub, updated_at = now() where id = v_profile.id;
      return jsonb_build_object('ok', true, 'created', false, 'id', v_profile.id, 'role', v_profile.role);
    end if;
  end if;

  insert into public.profiles (id, auth_uid, role, phone, full_name)
  values (coalesce(v_uid, gen_random_uuid()), v_sub, 'customer', v_phone, v_name)
  on conflict (id) do nothing
  returning * into v_profile;

  if v_profile.id is null then
    select * into v_profile from public.profiles p where p.auth_uid = v_sub;
  end if;
  return jsonb_build_object('ok', true, 'created', true, 'id', v_profile.id, 'role', v_profile.role);
end;
$fn$;
revoke all on function public.register_profile(text, text) from public, anon;
grant execute on function public.register_profile(text, text) to authenticated;

-- التسجيل بالطريقة القديمة يفضل يظبط auth_uid من الأول
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path to ''
as $fn$
declare
  v_phone text;
  v_name  text;
begin
  v_phone := nullif(regexp_replace(coalesce(new.raw_user_meta_data ->> 'phone', ''), '\D', '', 'g'), '');
  v_name  := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), '');

  if v_phone is not null and exists (select 1 from public.profiles p where p.phone = v_phone) then
    v_phone := null;
  end if;

  insert into public.profiles (id, auth_uid, role, phone, full_name)
  values (new.id, new.id::text, 'customer', v_phone, v_name)
  on conflict (id) do update set auth_uid = coalesce(public.profiles.auth_uid, excluded.auth_uid);

  return new;
end;
$fn$;
