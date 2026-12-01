insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('produk', 'produk', false, 524288, array['image/jpeg','image/webp']);

create policy produk_owner on storage.objects for all to authenticated
  using (bucket_id = 'produk' and public.owns_business(((storage.foldername(name))[1])::uuid))
  with check (bucket_id = 'produk' and public.owns_business(((storage.foldername(name))[1])::uuid));
