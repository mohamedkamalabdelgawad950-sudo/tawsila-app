-- Every function that still calls auth.uid() reads public.current_uid() instead.
-- auth.uid() casts the token subject to uuid, so a Firebase subject raises 22P02.
-- Idempotent: a second run finds nothing to change.
do $$
declare r record; v_def text; v_new text;
begin
  for r in select p.oid, p.proname
           from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prosrc ilike '%auth.uid()%'
           order by p.proname
  loop
    v_def := pg_get_functiondef(r.oid);
    v_new := regexp_replace(v_def, 'auth[[:space:]]*\.[[:space:]]*uid[[:space:]]*\([[:space:]]*\)', 'public.current_uid()', 'gi');
    if v_new <> v_def then execute v_new; end if;
  end loop;
end $$;
