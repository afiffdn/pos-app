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
