create table public.sales (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  device_id uuid not null,
  employee_id uuid, -- null = pemilik
  receipt_no text not null,
  sold_at timestamptz not null,
  subtotal bigint not null check (subtotal >= 0),
  discount bigint not null default 0 check (discount >= 0),
  tax_rate numeric(5,2) not null default 0 check (tax_rate between 0 and 100),
  tax_inclusive boolean not null default false,
  tax_amount bigint not null default 0 check (tax_amount >= 0),
  total bigint not null check (total >= 0),
  note text,
  voided_at timestamptz,
  void_reason text,
  unique (id, business_id),
  -- receipt_no tidak unik: nomor kembar tidak boleh menggagalkan penjualan; id yang mencegah dobel.
  check (voided_at is null or coalesce(trim(void_reason), '') <> ''),
  foreign key (device_id, business_id) references public.devices(device_id, business_id),
  foreign key (employee_id, business_id) references public.employees(id, business_id)
);

create table public.sale_items (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  sale_id uuid not null,
  product_id uuid not null,
  variant_id uuid,
  name text not null,
  qty numeric(12,3) not null check (qty > 0),
  unit_price bigint not null check (unit_price >= 0),
  unit_cost bigint not null check (unit_cost >= 0),
  discount bigint not null default 0 check (discount >= 0),
  line_total bigint not null check (line_total >= 0),
  check (line_total = round(qty * unit_price) - discount),
  foreign key (sale_id, business_id) references public.sales(id, business_id),
  foreign key (product_id, business_id) references public.products(id, business_id),
  foreign key (variant_id, business_id) references public.product_variants(id, business_id)
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  sale_id uuid not null,
  method text not null check (method in ('tunai','qris')),
  amount bigint not null check (amount >= 0),
  received bigint check (received >= 0),
  change bigint not null default 0 check (change >= 0),
  confirmed_at timestamptz,
  foreign key (sale_id, business_id) references public.sales(id, business_id)
);

-- Kirim ulang baris identik harus lolos; selain pembatalan, isi tidak boleh berubah.
create function public.guard_immutable() returns trigger language plpgsql as $$
begin
  if to_jsonb(new) = to_jsonb(old) then return new; end if;
  if tg_table_name = 'sales' then
    if old.voided_at is null
       and new.voided_at is not null and coalesce(trim(new.void_reason), '') <> ''
       and (to_jsonb(new) - 'voided_at' - 'void_reason')
         = (to_jsonb(old) - 'voided_at' - 'void_reason')
    then return new; end if;
  end if;
  raise exception 'transaksi tidak boleh diubah' using errcode = 'check_violation';
end $$;

create trigger immutable before update on public.sales
  for each row execute function public.guard_immutable();
alter table public.sales enable row level security;
create policy owner_all on public.sales for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.sales from anon, authenticated;

create trigger immutable before update on public.sale_items
  for each row execute function public.guard_immutable();
alter table public.sale_items enable row level security;
create policy owner_all on public.sale_items for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.sale_items from anon, authenticated;

create trigger immutable before update on public.payments
  for each row execute function public.guard_immutable();
alter table public.payments enable row level security;
create policy owner_all on public.payments for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.payments from anon, authenticated;

create index sales_receipt on public.sales (business_id, receipt_no);
