-- Firebase subjects are not uuid values and have no auth.users row, so every public
-- foreign key into auth.users blocked a Firebase user from holding a profile, an order,
-- an address, a coupon redemption or a driver record. The identity link is
-- profiles.auth_uid (added in Phase 0), so these keys are removed.
-- Consequence, deliberate: deleting an auth user no longer cascades into these tables;
-- account deletion is handled by public.delete_account() instead.
-- Idempotent: drop constraint if exists.
alter table public.profiles             drop constraint if exists profiles_id_fkey;
alter table public.favorites            drop constraint if exists favorites_user_id_fkey;
alter table public.order_ratings        drop constraint if exists order_ratings_customer_id_fkey;
alter table public.push_subscriptions   drop constraint if exists push_subscriptions_user_id_fkey;
alter table public.orders               drop constraint if exists orders_customer_id_fkey;
alter table public.orders               drop constraint if exists orders_driver_id_fkey;
alter table public.stores               drop constraint if exists stores_owner_id_fkey;
alter table public.addresses            drop constraint if exists addresses_user_id_fkey;
alter table public.coupon_redemptions   drop constraint if exists coupon_redemptions_user_id_fkey;
alter table public.driver_approvals     drop constraint if exists driver_approvals_driver_id_fkey;
alter table public.driver_cash_handovers drop constraint if exists driver_cash_handovers_driver_id_fkey;
