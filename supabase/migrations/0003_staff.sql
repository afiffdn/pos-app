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
