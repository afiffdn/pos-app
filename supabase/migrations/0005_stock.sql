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
