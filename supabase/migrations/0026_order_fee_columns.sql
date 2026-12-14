-- The fee-model work added these three columns to public.orders before it rewrote
-- place_order, price_cart, order_invoice, order_split and the settlement functions.
-- The fee-model SQL that was handed over does not create them, so a rebuild from the
-- pre-change dump fails on its first statement. Definitions below are copied from the
-- live catalogue; idempotent.
alter table public.orders add column if not exists fee_mode text not null default 'store';
alter table public.orders add column if not exists service_fee numeric not null default 0;
alter table public.orders add column if not exists service_fee_rate numeric;
