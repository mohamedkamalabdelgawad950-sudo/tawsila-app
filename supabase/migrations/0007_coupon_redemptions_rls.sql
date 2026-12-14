-- Row level security was off on coupon_redemptions, so its own-row policy was inert and
-- any signed-in user could read every customer's redemptions (user id, discount, order id).
-- No client app reads this table; place_order writes it as definer.
alter table public.coupon_redemptions enable row level security;
drop policy if exists coupon_redemptions_admin_read on public.coupon_redemptions;
create policy coupon_redemptions_admin_read on public.coupon_redemptions
  for select to authenticated using (public.is_platform_admin());
