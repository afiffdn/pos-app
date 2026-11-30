-- Dibuat dari supabase/migrations. Jalankan sekali di SQL Editor proyek kosong.
begin;
create function public.touch_updated_at() returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

create table public.businesses (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid() references auth.users(id),
  name text not null check (length(trim(name)) > 0),
  stock_enabled boolean not null default true,
  tax_enabled boolean not null default false,
  tax_rate numeric(5,2) not null default 0 check (tax_rate between 0 and 100),
  tax_inclusive boolean not null default false,
  qris_path text,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger touch before update on public.businesses
  for each row execute function public.touch_updated_at();

alter table public.businesses enable row level security;
create policy owner_select on public.businesses for select using (owner_id = auth.uid());
create policy owner_insert on public.businesses for insert with check (owner_id = auth.uid());
create policy owner_update on public.businesses for update
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
-- Usaha diarsipkan, tidak dihapus.
revoke delete, truncate on public.businesses from anon, authenticated;

create function public.owns_business(b uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from businesses where id = b and owner_id = auth.uid())
$$;
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  name text not null check (length(trim(name)) > 0),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, business_id)
);

create table public.units (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  name text not null check (length(trim(name)) > 0),
  allow_decimal boolean not null default false,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, business_id)
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  category_id uuid,
  unit_id uuid,
  name text not null check (length(trim(name)) > 0),
  type text not null default 'barang' check (type in ('barang','jasa')),
  barcode text,
  price bigint not null check (price >= 0),
  cost bigint not null default 0 check (cost >= 0),
  track_stock boolean not null default true,
  min_stock numeric(12,3) not null default 0 check (min_stock >= 0),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, business_id),
  foreign key (category_id, business_id) references public.categories(id, business_id),
  foreign key (unit_id, business_id) references public.units(id, business_id)
);
create unique index products_barcode on public.products (business_id, barcode)
  where barcode is not null and archived_at is null;

create table public.product_variants (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  product_id uuid not null,
  name text not null check (length(trim(name)) > 0),
  barcode text,
  price bigint not null check (price >= 0),
  cost bigint not null default 0 check (cost >= 0),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, business_id),
  foreign key (product_id, business_id) references public.products(id, business_id)
);
create unique index variants_barcode on public.product_variants (business_id, barcode)
  where barcode is not null and archived_at is null;

create trigger touch before update on public.categories
  for each row execute function public.touch_updated_at();
alter table public.categories enable row level security;
create policy owner_all on public.categories for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.categories from anon, authenticated;

create trigger touch before update on public.units
  for each row execute function public.touch_updated_at();
alter table public.units enable row level security;
create policy owner_all on public.units for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.units from anon, authenticated;

create trigger touch before update on public.products
  for each row execute function public.touch_updated_at();
alter table public.products enable row level security;
create policy owner_all on public.products for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.products from anon, authenticated;

create trigger touch before update on public.product_variants
  for each row execute function public.touch_updated_at();
alter table public.product_variants enable row level security;
create policy owner_all on public.product_variants for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.product_variants from anon, authenticated;
create table public.employees (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  name text not null check (length(trim(name)) > 0),
  -- PBKDF2-HMAC-SHA256, 100000 iterasi, base64. PIN asli tidak pernah dikirim.
  pin_hash text not null,
  pin_salt text not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, business_id)
);
create trigger touch before update on public.employees
  for each row execute function public.touch_updated_at();

-- id = baris, device_id = HP. Satu HP bisa terdaftar di beberapa usaha.
create table public.devices (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  device_id uuid not null,
  label text not null,
  claimed_at timestamptz not null default now(),
  unique (device_id, business_id)
);

alter table public.businesses add column active_device_id uuid;
alter table public.businesses add foreign key (active_device_id, id)
  references public.devices(device_id, business_id);

alter table public.employees enable row level security;
create policy owner_all on public.employees for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.employees from anon, authenticated;

alter table public.devices enable row level security;
create policy owner_all on public.devices for all
  using (public.owns_business(business_id)) with check (public.owns_business(business_id));
revoke delete, truncate on public.devices from anon, authenticated;

create function public.claim_device(b uuid, device uuid, label text) returns void
  language plpgsql security invoker set search_path = public as $$
begin
  if not owns_business(b) then raise exception 'bukan usaha Anda'; end if;
  insert into devices (business_id, device_id, label)
    values (b, claim_device.device, claim_device.label)
    on conflict (device_id, business_id)
    do update set label = excluded.label, claimed_at = now();
  update businesses set active_device_id = claim_device.device where id = b;
end $$;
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
create table public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id),
  product_id uuid not null,
  variant_id uuid,
  qty numeric(12,3) not null check (qty <> 0), -- masuk +, keluar -
  reason text not null check (reason in ('masuk','penyesuaian','jual','batal')),
  sale_id uuid,
  reverses uuid unique references public.stock_movements(id), -- hanya diisi server
  note text,
  created_at timestamptz not null default now(),
  check (reason not in ('jual','batal') or sale_id is not null),
  check (reason <> 'jual' or qty < 0),
  check ((reason = 'batal') = (reverses is not null)),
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

-- Pengembalian stok dibuat server, supaya pembatalan dari web dan HP tidak dobel.
create function public.guard_batal() returns trigger language plpgsql as $$
begin
  -- baris yang sudah ada boleh dikirim ulang; guard_immutable menjaga isinya
  if new.reason = 'batal' and pg_trigger_depth() < 2
     and not exists (select 1 from public.stock_movements where id = new.id) then
    raise exception 'baris batal dibuat oleh server' using errcode = 'check_violation';
  end if;
  return new;
end $$;
create trigger server_only_batal before insert on public.stock_movements
  for each row execute function public.guard_batal();

create function public.reverse_stock(s uuid) returns void
  language plpgsql security invoker set search_path = public as $$
begin
  insert into stock_movements (business_id, product_id, variant_id, qty, reason, sale_id, reverses)
    select m.business_id, m.product_id, m.variant_id, -m.qty, 'batal', m.sale_id, m.id
    from stock_movements m
    where m.sale_id = s and m.reason = 'jual'
      and not exists (select 1 from stock_movements r where r.reverses = m.id);
end $$;

create function public.on_sale_voided() returns trigger language plpgsql as $$
begin
  if old.voided_at is null and new.voided_at is not null then
    perform public.reverse_stock(new.id);
  end if;
  return null;
end $$;
create trigger restore_stock after update on public.sales
  for each row execute function public.on_sale_voided();

-- Baris jual bisa sampai setelah penjualannya dibatalkan.
create function public.on_late_sale_movement() returns trigger language plpgsql as $$
begin
  if exists (select 1 from public.sales where id = new.sale_id and voided_at is not null) then
    perform public.reverse_stock(new.sale_id);
  end if;
  return null;
end $$;
create trigger restore_late after insert on public.stock_movements
  for each row when (new.reason = 'jual') execute function public.on_late_sale_movement();

-- Saldo boleh negatif: dua penjualan offline tidak boleh saling menolak.
create view public.stock_balances with (security_invoker = true) as
  select business_id, product_id, variant_id, sum(qty)::numeric(12,3) as qty
  from public.stock_movements group by business_id, product_id, variant_id;
revoke insert, update, delete, truncate on public.stock_balances from anon, authenticated;
-- Proyek Supabase baru tidak membuka tabel ke Data API tanpa GRANT eksplisit.
-- Tidak ada delete/truncate, dan anon tidak diberi apa pun. RLS tetap berlaku.
grant usage on schema public to authenticated;
grant select, insert, update on
  public.businesses, public.categories, public.units, public.products,
  public.product_variants, public.employees, public.devices, public.sales,
  public.sale_items, public.payments, public.stock_movements
  to authenticated;
grant select on public.stock_balances to authenticated;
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
commit;
