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
