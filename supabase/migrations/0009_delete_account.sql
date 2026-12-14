create or replace function public.delete_account(p_user_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_me uuid := public.current_uid();
  v_target uuid;
  v_profile public.profiles;
  v_stores int := 0;
  v_orders int := 0;
begin
  if v_me is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_target := coalesce(p_user_id, v_me);
  if v_target <> v_me and not public.is_platform_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  select * into v_profile from public.profiles p where p.id = v_target;
  if v_profile.id is null then
    return jsonb_build_object('ok', false, 'reason', 'profile_not_found');
  end if;

  select count(*) into v_stores from public.stores s where s.owner_id = v_target;
  if v_stores > 0 then
    return jsonb_build_object('ok', false, 'reason', 'owns_stores', 'stores', v_stores);
  end if;

  -- orders stay for the store's records; the personal fields come off
  update public.orders o
     set customer_id = null,
         customer_email = null,
         phone = '',
         address = '—',
         customer_lat = null,
         customer_lng = null
   where o.customer_id = v_target;
  get diagnostics v_orders = row_count;

  update public.orders o set driver_id = null where o.driver_id = v_target;
  update public.complaints c set customer_id = null, customer_phone = null where c.customer_id = v_target;

  delete from public.push_subscriptions   where user_id = v_target;
  delete from public.favorites            where user_id = v_target;
  delete from public.addresses            where user_id = v_target;
  delete from public.order_ratings        where customer_id = v_target;
  delete from public.driver_ratings       where customer_id = v_target or driver_id = v_target;
  delete from public.coupon_redemptions   where user_id = v_target;
  delete from public.referrals            where referrer_id = v_target or referred_id = v_target;
  delete from public.driver_locations     where driver_id = v_target;
  delete from public.driver_pricing       where driver_id = v_target;
  delete from public.driver_approvals     where driver_id = v_target;
  delete from public.driver_cash_handovers where driver_id = v_target;
  delete from public.profiles             where id = v_target;

  return jsonb_build_object('ok', true, 'removed', v_target, 'orders_kept', v_orders);
end;
$function$;

revoke all on function public.delete_account(uuid) from public, anon;
grant execute on function public.delete_account(uuid) to authenticated, service_role;
