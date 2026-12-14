-- 0032 put the filer branch inside the policy's own subquery, and so did 0025 put the
-- store-owner branch there. That subquery runs as the caller, so it is filtered by the
-- row policies on complaints and stores: a merchant cannot read the complaints table, so
-- the EXISTS never matched and only the platform admin could read a reply. The customer
-- branch would have failed for the same reason.
-- Fix: decide visibility in one security-definer function that bypasses those policies and
-- returns a boolean, exactly like owns_store_folder does for storage.
create or replace function public.can_read_complaint(p_complaint_id uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from public.complaints c
    join public.stores s on s.id = c.store_id
    where c.id = p_complaint_id
      and (
        (c.customer_id = public.current_uid() and c.filed_by = 'customer')
        or s.owner_id = public.current_uid()
        or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = public.my_phone())
      )
  )
$function$;

revoke all on function public.can_read_complaint(uuid) from public, anon;
grant execute on function public.can_read_complaint(uuid) to authenticated, service_role;

alter policy complaint_replies_read on public.complaint_replies using (
  public.is_platform_admin() or public.can_read_complaint(complaint_id)
);
