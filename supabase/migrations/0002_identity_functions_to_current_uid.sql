-- Point the three identity functions at current_uid() instead of auth.uid(),
-- so a non-UUID (Firebase) subject never gets cast to uuid.
create or replace function public.register_profile(p_full_name text default null, p_phone text default null)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_sub text := coalesce(nullif(auth.jwt() ->> 'sub', ''), public.current_uid()::text);
  v_uid uuid := public.current_uid();
  v_profile public.profiles;
  v_phone text := nullif(btrim(coalesce(p_phone, '')), '');
  v_name text := nullif(btrim(coalesce(p_full_name, '')), '');
begin
  if v_sub is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if length(coalesce(v_phone, '')) > 20 then raise exception 'bad_phone'; end if;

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
$function$;

create or replace function public.my_referral_code()
returns text
language sql
stable security definer
set search_path to ''
as $function$
  select p.referral_code from public.profiles p where p.id = public.current_uid();
$function$;

create or replace function public.is_platform_admin()
returns boolean
language sql
stable security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from public.admin_emails a
    where lower(a.email) = lower(coalesce(
      nullif(auth.jwt() ->> 'email', ''),
      (select u.email from auth.users u where u.id = public.current_uid())
    ))
  )
$function$;
