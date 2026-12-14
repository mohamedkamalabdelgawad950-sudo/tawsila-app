-- Fix A: current_uid() must never cast a non-UUID subject (Firebase UID) to uuid.
-- Supabase tokens: subject is a UUID -> returned directly, exactly as auth.uid() did.
-- Firebase tokens: subject is not a UUID -> mapped through profiles.auth_uid.
create or replace function public.current_uid()
returns uuid
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_sub  text;
  v_uid  uuid;
begin
  v_sub := coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'
  );
  if v_sub is null or v_sub = '' then
    return null;
  end if;
  if v_sub ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    return v_sub::uuid;
  end if;
  select p.id into v_uid from public.profiles p where p.auth_uid = v_sub limit 1;
  return v_uid;
end;
$function$;

grant execute on function public.current_uid() to anon, authenticated, service_role;
