-- Text representation only, no numeric change. settings_save() stores
-- (percent / 100)::text, which PostgreSQL renders as 0.050000 for 5 percent; a dump taken
-- before that call ran holds 0.05 for the same number. This makes a rebuilt database show
-- the same text as live so a comparison does not flag four lines of noise.
-- No-op on live (the value is already 0.050000) and no-op on a second run.
update public.app_settings
   set value = to_char(value::numeric, 'FM0.000000')
 where key = 'platform_commission_rate'
   and value ~ '^[0-9]+(\.[0-9]+)?$'
   and value <> to_char(value::numeric, 'FM0.000000');
