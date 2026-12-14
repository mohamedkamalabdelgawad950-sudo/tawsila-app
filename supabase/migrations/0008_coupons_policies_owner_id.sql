-- coupons policies identified the merchant by phone only, so a merchant whose profile
-- has no phone could not create or edit a coupon. Align them with the stores policies.
alter policy coupons_merchant_read on public.coupons using (
  (store_id is not null) and (store_id in (
    select s.id from public.stores s
    where (s.owner_id = public.current_uid())
       or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = public.my_phone())
  ))
);
alter policy coupons_merchant_update on public.coupons using (
  (store_id is not null) and (store_id in (
    select s.id from public.stores s
    where (s.owner_id = public.current_uid())
       or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = public.my_phone())
  ))
) with check (
  (store_id is not null) and (store_id in (
    select s.id from public.stores s
    where (s.owner_id = public.current_uid())
       or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = public.my_phone())
  ))
);
alter policy coupons_merchant_write on public.coupons with check (
  (store_id is not null) and (store_id in (
    select s.id from public.stores s
    where (s.owner_id = public.current_uid())
       or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = public.my_phone())
  ))
);
