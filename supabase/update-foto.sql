-- Tambahan foto produk untuk database yang sudah terpasang. Jalankan sekali di SQL Editor.
begin;
-- Foto produk opsional. Berkas di bucket 'produk': <business_id>/<product_id>.<ext>
alter table public.products add column photo_path text
  check (photo_path is null or starts_with(photo_path, business_id::text || '/'));
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('produk', 'produk', false, 524288, array['image/jpeg','image/webp']);

create policy produk_owner on storage.objects for all to authenticated
  using (bucket_id = 'produk' and public.owns_business(((storage.foldername(name))[1])::uuid))
  with check (bucket_id = 'produk' and public.owns_business(((storage.foldername(name))[1])::uuid));
commit;
