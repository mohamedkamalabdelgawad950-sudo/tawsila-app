-- Item 20, server side: the app's email-verification gate only guards the app. Anyone
-- calling the API directly skipped it, so an unverified Firebase account could place an
-- order. This adds one helper that answers "is this caller's email verified" and refuses
-- place_order otherwise.
--
-- Note on the Supabase side, measured not assumed: Supabase's mailer_autoconfirm is ON, so
-- every Supabase signup is auto-confirmed and this check passes trivially there. The check
-- only bites on the Firebase path, which is the one the app uses. If the Supabase signup
-- path is kept, auto-confirm has to be turned off for verification to mean anything.
--
-- Firebase tokens carry the state as an email_verified claim, so a token minted before
-- verification keeps saying false until it is refreshed; the app forces that refresh the
-- moment verification succeeds. Supabase tokens carry no such claim, so the state is read
-- live from auth.users.email_confirmed_at and is never stale.
--
-- register_profile is deliberately NOT gated: the app calls it during signup, before the
-- verification screen, and gating it would break signup for every new user. It grants no
-- access to orders or money, so the ordering path is the one that matters.
create or replace function public.caller_email_verified()
returns boolean
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_claims jsonb := coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb);
  v_sub text;
  v_confirmed timestamp with time zone;
begin
  if v_claims ? 'email_verified' then
    return coalesce((v_claims ->> 'email_verified')::boolean, false);
  end if;
  v_sub := coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''), v_claims ->> 'sub');
  if v_sub is null or v_sub = '' then return false; end if;
  if v_sub !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    -- غير معرّف uuid ومفيش claim: مش نقدر نضمن حاجة.
    return false;
  end if;
  select u.email_confirmed_at into v_confirmed from auth.users u where u.id = v_sub::uuid;
  return v_confirmed is not null;
end;
$function$;

revoke all on function public.caller_email_verified() from public, anon;
grant execute on function public.caller_email_verified() to authenticated, service_role;

do $$
declare
  v_def text;
  v_new text;
  v_anchor text := 'if v_uid is null then raise exception ''not_authenticated'' using errcode = ''28000''; end if;';
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'place_order';
  if v_def is null then raise exception 'place_order not found'; end if;
  if position('email_not_verified' in v_def) > 0 then return; end if;
  v_new := replace(v_def, v_anchor,
    v_anchor || chr(10) ||
    '  if not public.caller_email_verified() then raise exception ''email_not_verified'' using errcode = ''28000''; end if;');
  if v_new = v_def then
    raise exception 'place_order auth check not found, refusing to guess';
  end if;
  execute v_new;
end $$;
