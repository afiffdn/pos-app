-- Foto produk opsional. Berkas di bucket 'produk': <business_id>/<product_id>.<ext>
alter table public.products add column photo_path text
  check (photo_path is null or starts_with(photo_path, business_id::text || '/'));
