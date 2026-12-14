-- register_profile: a phone that belongs to another account is an error the client can show,
-- not a silent drop. Nothing is written in that case.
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

  -- رقم تابع لحساب تاني: خطأ واضح للعميل، ومفيش أي كتابة
  if v_phone is not null then
    select * into v_profile from public.profiles p where p.phone = v_phone and p.auth_uid is distinct from v_sub limit 1;
    if v_profile.id is not null then
      return jsonb_build_object('ok', false, 'reason', 'phone_taken');
    end if;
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
