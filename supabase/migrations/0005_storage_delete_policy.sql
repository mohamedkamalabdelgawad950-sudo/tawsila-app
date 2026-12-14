-- The storage delete policy was the last auth.uid() in a policy, and it also matched the
-- store folder against stores.name instead of the object's own folder, so a merchant could
-- never delete their own product image. Both fixed here by reusing owns_store_folder().
-- Idempotent, and skipped on databases without the storage schema.
do $$
begin
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
             where n.nspname = 'storage' and c.relname = 'objects') then
    execute $p$alter policy "merchant delete own product images" on storage.objects
      using ((bucket_id = 'product-images'::text)
             and public.owns_store_folder((storage.foldername(name))[1]))$p$;
  end if;
end $$;
