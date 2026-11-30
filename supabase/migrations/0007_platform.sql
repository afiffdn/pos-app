insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('qris', 'qris', false, 2097152, array['image/png','image/jpeg']);

-- Berkas disimpan di <business_id>/qris.<ext>
create policy qris_owner on storage.objects for all to authenticated
  using (bucket_id = 'qris' and public.owns_business(((storage.foldername(name))[1])::uuid))
  with check (bucket_id = 'qris' and public.owns_business(((storage.foldername(name))[1])::uuid));

create publication powersync for table
  public.businesses, public.categories, public.units, public.products,
  public.product_variants, public.employees, public.devices, public.sales,
  public.sale_items, public.payments, public.stock_movements;
