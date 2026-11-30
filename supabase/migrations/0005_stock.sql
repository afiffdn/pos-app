create table public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  product_id uuid not null,
  variant_id uuid,
  qty numeric(12,3) not null check (qty <> 0), -- masuk +, keluar -
  reason text not null check (reason in ('masuk','penyesuaian','jual','batal')),
  sale_id uuid,
  note text,
  created_at timestamptz not null default now(),
  foreign key (product_id, business_id) references public.products(id, business_id),
  foreign key (variant_id, business_id) references public.product_variants(id, business_id),
  foreign key (sale_id, business_id) references public.sales(id, business_id)
);
create index stock_movements_item on public.stock_movements (business_id, product_id, variant_id);
create trigger immutable before update on public.stock_movements
  for each row execute function public.guard_immutable();
alter table public.stock_movements enable row level security;
create policy owner_all on public.stock_movements for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.stock_movements from anon, authenticated;

-- Saldo boleh negatif: dua penjualan offline tidak boleh saling menolak.
create view public.stock_balances with (security_invoker = true) as
  select business_id, product_id, variant_id, sum(qty)::numeric(12,3) as qty
  from public.stock_movements group by business_id, product_id, variant_id;
revoke insert, update, delete, truncate on public.stock_balances from anon, authenticated;
