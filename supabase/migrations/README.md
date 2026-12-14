# Tawsila database migrations

Set: 37 numbered .sql files plus this README, built 2026-12-14 15:17 EET.
If the file count does not match what you were told, you have an older tarball.
The authoritative copy is the last commit that touches this directory: git log -1 -- supabase/migrations

Applied in numeric order. Verified the only way that counts: a database rebuilt from
`tawsila-dump-20261214-0153.dump` plus the files below is indistinguishable from live on
tables, views, columns, constraints, indexes, triggers, policies and row-level-security flags.

## Why the comparison is the real guard

Every function body is compared by hash against live, not just by name. That is what makes
this set trustworthy: a function that exists on live and not in the set shows up as a
difference, and a function whose body differs by one line shows up too. A function whose
body calls something that does not exist is created without complaint by PostgreSQL, so
nothing else would catch a forgotten migration. The comparison catches it, not carefulness.
Run it before trusting the set: rebuild from the dump, apply the replay set, compare.

Two things the comparison does not see, so do not let them hide:
- hash prosrc with trailing whitespace normalised, or a single trailing newline reports as a
  difference forever and people learn to ignore the output;
- a body-only hash does not notice a change to a function's search_path, security definer or
  other attributes. Compare those columns too if a migration touches them.

`select public.assert_place_order_guard();` checks the one invariant that a body hash cannot
protect on its own: place_order must keep the verified-caller check. Run it after any
migration that rewrites place_order.

## Two groups

**0001-0009, 0025-0036: replay these.** They are the work done after that dump was taken
(the Firebase auth migration, the coupon security fix, the complaint features, the fee model).
On the dump: `psql -f` each in order. Result on 2026-12-14: **0 diff lines**, on policies,
functions, columns, tables, views, constraints, indexes, triggers, RLS flags and settings.

**0010-0024: the record of earlier work, do not replay onto the dump.** Their effects are
already inside the dump. 0010 is not idempotent and fails if re-run on a database that has it.

## What each file does
- 0001 current_uid() reads the token subject and never casts a non-uuid (Firebase) id to uuid.
- 0002 register_profile, my_referral_code, is_platform_admin onto current_uid().
- 0003 every function still calling auth.uid() rewritten (idempotent loop).
- 0004 every public row policy onto current_uid() (idempotent loop).
- 0005 the storage delete policy, plus a fix for a folder-name bug that blocked merchants.
- 0006 eleven public foreign keys to auth.users dropped (account deletion now in code).
- 0007 row level security enabled on coupon_redemptions, which was leaking every customer's.
- 0008 coupons policies identify the merchant by owner_id with the phone fallback.
- 0009 delete_account(): dependents removed, orders kept with personal fields detached.
- 0025 complaint_replies table, merchant_complaints, complaint_reply, complaint_close.
- 0026 the three orders fee columns the fee-model work assumed existed.
- 0027 an earlier, partial fee-model file from the other side (superseded by 0030, kept for the record).
- 0028 complaints.filed_by and merchant_file_complaint; merchant inbox reports filed_by.
- 0029 RECONSTRUCTED FROM LIVE, not anyone's intent: orders_business view, stores.is_test,
  store_is_test(), settlement_save().
- 0030 the other side's complete fee-model SQL.
- 0032 the complaint's own filer can read the replies on their complaint, guarded by filed_by.
- 0033 visibility for complaint replies moved into the definer function can_read_complaint();
  without it the policy's subquery ran as the caller and only the admin could ever read a reply.
- 0035 perf indexes: stores (name) where active, and orders (store_id, created_at desc).
- 0036 search_menu_items() plus normalize_arabic() and the pg_trgm GIN index on the
  normalised item name; grants to anon and authenticated, and a PostgREST schema reload.
- 0037 hardening: the guard splice repeated with a single-overload assertion and a test for
  the function call rather than a word, plus assert_place_order_guard() and comments on both
  functions saying the guard is mandatory and where it came from.
- 0031 text representation only: settings_save stores the rate as `0.050000`, a dump taken
  before that call holds `0.05`. Same number; this makes the text match so the comparison
  shows zero lines. No-op on live and on a second run.

## Before a restore
The dump does not contain the auth schema. A restore needs: PostgreSQL client 17.12, a stub
auth schema with auth.users and the auth.uid/jwt/role stubs, the 16 auth.users rows, the
supabase_realtime publication, and the anon/authenticated/service_role roles.
