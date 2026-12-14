-- Every public row policy compares identities through public.current_uid() instead of
-- auth.uid(), so a non-uuid (Firebase) subject is matched by profiles.auth_uid rather
-- than being cast to uuid. Roles, commands and clauses are preserved.
-- Idempotent: a second run finds nothing to change.
do $$
declare r record; v_qual text; v_check text; v_sql text;
begin
  for r in select schemaname, tablename, policyname, qual, with_check
           from pg_policies
           where schemaname = 'public'
             and (qual ~* 'auth\s*\.\s*uid\s*\(' or with_check ~* 'auth\s*\.\s*uid\s*\(')
           order by tablename, policyname
  loop
    v_qual  := regexp_replace(r.qual,       'auth\s*\.\s*uid\s*\(\s*\)', 'public.current_uid()', 'g');
    v_check := regexp_replace(r.with_check, 'auth\s*\.\s*uid\s*\(\s*\)', 'public.current_uid()', 'g');
    v_sql := format('alter policy %I on %I.%I', r.policyname, r.schemaname, r.tablename);
    if v_qual  is not null then v_sql := v_sql || format(' using (%s)', v_qual); end if;
    if v_check is not null then v_sql := v_sql || format(' with check (%s)', v_check); end if;
    execute v_sql;
  end loop;
end $$;
