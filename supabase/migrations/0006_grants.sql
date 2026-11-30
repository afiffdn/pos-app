-- Proyek Supabase baru tidak membuka tabel ke Data API tanpa GRANT eksplisit.
-- Tidak ada delete/truncate, dan anon tidak diberi apa pun. RLS tetap berlaku.
grant usage on schema public to authenticated;
grant select, insert, update on
  public.businesses, public.categories, public.units, public.products,
  public.product_variants, public.employees, public.devices, public.sales,
  public.sale_items, public.payments, public.stock_movements
  to authenticated;
grant select on public.stock_balances to authenticated;
