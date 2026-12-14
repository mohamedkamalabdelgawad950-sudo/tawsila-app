-- The complaint's own filer can read the replies on their own complaint. Admin and store-owner
-- branches are unchanged. filed_by = 'customer' keeps this to the filer: on a merchant-filed
-- complaint customer_id is the subject, not the filer.
alter policy complaint_replies_read on public.complaint_replies using (
  public.is_platform_admin() or exists (
    select 1
    from public.complaints c
    join public.stores s on s.id = c.store_id
    where c.id = complaint_replies.complaint_id
      and (
        (c.customer_id = public.current_uid() and c.filed_by = 'customer')
        or s.owner_id = public.current_uid()
        or (s.owner_id is null and coalesce(s.owner_phone,'') <> '' and s.owner_phone = public.my_phone())
      )
  )
);
