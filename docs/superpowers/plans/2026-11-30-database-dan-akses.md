# Database dan Aturan Akses Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Database Supabase untuk POS UMKM, dengan data per pemilik terpisah dan transaksi yang aman dikirim ulang dari HP.

**Architecture:** Semua skema berupa migrasi SQL di `supabase/migrations/`. Akses dibatasi Row Level Security berdasarkan `businesses.owner_id`. Test berupa file SQL yang dijalankan di Postgres 16 sekali pakai, dengan tiruan kecil untuk skema `auth` milik Supabase.

**Tech Stack:** Supabase (Postgres, Auth, Storage), Postgres 16, `psql`, bash.

**Spec:** https://claude.ai/artifact/U86Gij2pF4pnMga7HTHtEr ("Rancangan Aplikasi POS UMKM", disetujui 2026-11-30)

**Urutan rencana:** ini rencana 1 dari 3. Rencana 2: web dashboard (Next.js statis, termasuk layar login). Rencana 3: aplikasi kasir Flutter, PowerSync, PIN, struk.

## Global Constraints

- ID `uuid`, dibuat di perangkat; `default gen_random_uuid()` hanya cadangan.
- Uang `bigint` rupiah, tidak negatif kecuali disebut lain.
- Jumlah barang `numeric(12,3)`. Subtotal dibulatkan ke rupiah terdekat: `round(qty * unit_price)`.
- Setiap tabel data usaha punya `business_id uuid not null` dan RLS aktif.
- Relasi antar tabel usaha memakai foreign key gabungan `(x_id, business_id)`, sehingga tidak bisa menunjuk data usaha lain.
- Usaha diarsipkan (`archived_at`), tidak dihapus.
- Transaksi selesai tidak diubah atau dihapus, hanya dibatalkan.
- Satu akun pemilik; pendaftaran umum ditutup. Karyawan tidak punya akun.
- Tidak ada shift, kasbon, atau QRIS otomatis.
- Pembayaran hanya `tunai` atau `qris`.
- Paket gratis: Supabase 500 MB database.

## Review Focus

- Transaksi yang sama dikirim dua kali (sinyal putus saat mengirim): tersimpan satu kali, tanpa error. Diuji di Task 4.
- Akun B mengirim baris dengan `business_id` atau `product_id` milik akun A: ditolak. Diuji di Task 2.
- Produk dihapus setelah pernah terjual: riwayat tetap utuh, produk hanya diarsipkan. Diuji di Task 4.
- Dua transaksi offline menghabiskan stok yang sama: keduanya diterima, stok boleh negatif. Diuji di Task 5.
- HP lama mengirim antrean setelah perangkat diambil alih: transaksinya tetap diterima, tidak hilang. Diuji di Task 4.

## File Structure

| File | Tanggung jawab |
| --- | --- |
| `tests/run.sh` | Buat ulang database uji, terapkan migrasi, jalankan test |
| `tests/shim.sql` | Tiruan `auth.users`, `auth.uid()`, role `authenticated` |
| `tests/helpers.sql` | `test.login`, `test.fails` |
| `supabase/migrations/0001_businesses.sql` | Usaha dan akses pemilik |
| `supabase/migrations/0002_catalog.sql` | Kategori, satuan, produk, varian |
| `supabase/migrations/0003_staff.sql` | Karyawan dan perangkat kasir |
| `supabase/migrations/0004_sales.sql` | Transaksi, item, pembayaran, pembatalan |
| `supabase/migrations/0005_stock.sql` | Pergerakan stok dan saldo |
| `supabase/migrations/0006_platform.sql` | Bucket QRIS dan publikasi PowerSync |

---

### Task 1: Rangka test dan tabel usaha

**Files:**
- Create: `tests/run.sh`, `tests/shim.sql`, `tests/helpers.sql`, `supabase/migrations/0001_businesses.sql`
- Test: `tests/01_businesses.sql`

**Interfaces:**
- Produces: `public.businesses(id uuid pk, owner_id uuid not null default auth.uid(), name text not null, stock_enabled bool default true, tax_enabled bool default false, tax_rate numeric(5,2) default 0, tax_inclusive bool default false, qris_path text, archived_at timestamptz, created_at timestamptz, updated_at timestamptz)`
- Produces: `public.owns_business(b uuid) returns boolean` (`security definer`, `stable`)
- Produces: `test.login(u uuid) returns void` (set role `authenticated` dan klaim `sub`), `test.fails(sql text) returns void` (error bila `sql` berhasil)
- Produces: `bash tests/run.sh`, memakai `DATABASE_URL` yang menunjuk database uji bernama `pos_test`

- [ ] **Step 1: Siapkan repo dan rangka test**

`git init`. `tests/shim.sql` membuat skema `auth`, tabel `auth.users(id uuid primary key)`, fungsi `auth.uid()` yang membaca `current_setting('request.jwt.claim.sub', true)::uuid`, role `authenticated` (bila belum ada), grant `usage` pada skema `public`, `auth`, `test`, dan default privileges `select, insert, update, delete` pada tabel `public` untuk `authenticated`. `run.sh` menolak jalan bila nama database di `DATABASE_URL` bukan `pos_test`, lalu `drop schema public, auth, test cascade`, buat ulang, dan jalankan shim, helpers, migrasi, serta `tests/[0-9]*.sql` dengan `psql -v ON_ERROR_STOP=1`. Setiap file test dibungkus `begin; ... rollback;`.

- [ ] **Step 2: Tulis test yang gagal** (`tests/01_businesses.sql`)

```sql
begin;
insert into auth.users values
 ('00000000-0000-0000-0000-00000000000a'),('00000000-0000-0000-0000-00000000000b');
select test.login('00000000-0000-0000-0000-00000000000a');
insert into businesses(id,name) values ('10000000-0000-0000-0000-000000000001','Toko A');
do $$ begin assert (select count(*) from businesses)=1; end $$;
select test.fails($q$ delete from businesses $q$);
select test.fails($q$ update businesses set tax_rate = 101 $q$);
select test.login('00000000-0000-0000-0000-00000000000b');
do $$ begin assert (select count(*) from businesses)=0, 'B melihat usaha A'; end $$;
select test.fails($q$ insert into businesses(name,owner_id)
 values ('x','00000000-0000-0000-0000-00000000000a') $q$);
rollback;
```

- [ ] **Step 3: Jalankan** `bash tests/run.sh`. Diharapkan gagal: `relation "businesses" does not exist`.

- [ ] **Step 4: Tulis `0001_businesses.sql`**

Kolom seperti di Interfaces, `check (tax_rate between 0 and 100)`, `check (length(trim(name)) > 0)`. RLS: `select`, `insert`, `update` hanya bila `owner_id = auth.uid()`. `revoke delete` dari `authenticated`. Trigger `touch_updated_at()` mengisi `updated_at`.

- [ ] **Step 5: Jalankan** `bash tests/run.sh`. Diharapkan keluar dengan kode 0.

- [ ] **Step 6: Commit** `feat: businesses with owner-only access`

### Task 2: Katalog produk

**Files:**
- Create: `supabase/migrations/0002_catalog.sql`
- Test: `tests/02_catalog.sql`

**Interfaces:**
- Consumes: `businesses`, `owns_business`, `touch_updated_at()`
- Produces (semua punya `id`, `business_id`, `archived_at`, `created_at`, `updated_at`, dan `unique (id, business_id)`):
  - `categories(name)`
  - `units(name, allow_decimal bool default false)`
  - `products(category_id, unit_id, name, type text default 'barang', barcode text, price bigint, cost bigint default 0, track_stock bool default true, min_stock numeric(12,3) default 0)`
  - `product_variants(product_id, name, barcode text, price bigint, cost bigint default 0)`

- [ ] **Step 1: Tulis test yang gagal.** Siapkan akun A dan B, masing-masing satu usaha, satu satuan, satu produk. Assert:
  - A menyimpan produk `price = 15000`, `barcode = '899'`; berhasil.
  - Produk kedua di usaha yang sama dengan barcode `'899'`: `test.fails`.
  - Barcode `'899'` di usaha B: berhasil.
  - `type = 'sewa'`: `test.fails`. `price = -1`: `test.fails`.
  - B insert produk dengan `business_id` usaha A: `test.fails`.
  - B insert produk di usahanya dengan `unit_id` milik A: `test.fails`.
  - B insert varian di usahanya untuk `product_id` milik A: `test.fails`.
  - B `select count(*) from products` hanya menghitung miliknya.

- [ ] **Step 2: Jalankan** `bash tests/run.sh`. Diharapkan gagal: `relation "units" does not exist`.

- [ ] **Step 3: Tulis `0002_catalog.sql`**

`check (type in ('barang','jasa'))`. Barcode unik lewat partial index `(business_id, barcode) where barcode is not null and archived_at is null`, per tabel. Satu policy `for all using (owns_business(business_id)) with check (owns_business(business_id))` per tabel. `revoke delete` pada keempat tabel.

- [ ] **Step 4: Jalankan** `bash tests/run.sh`. Diharapkan lulus.

- [ ] **Step 5: Commit** `feat: catalog tables`

### Task 3: Karyawan dan perangkat kasir

**Files:**
- Create: `supabase/migrations/0003_staff.sql`
- Test: `tests/03_staff.sql`

**Interfaces:**
- Produces: `employees(id, business_id, name, pin_hash text, pin_salt text, active bool default true, created_at, updated_at, unique(id,business_id))`
- Produces: `devices(id, business_id, label text, claimed_at timestamptz, unique(id,business_id))` dan kolom `businesses.active_device_id uuid`
- Produces: `claim_device(b uuid, device uuid, label text) returns void`: mendaftarkan perangkat dan menjadikannya aktif
- Format PIN untuk rencana 3: 6 digit, PBKDF2-HMAC-SHA256, 100000 iterasi, base64. PIN asli tidak pernah dikirim ke server.

- [ ] **Step 1: Tulis test yang gagal.** Assert: A memanggil `claim_device` untuk perangkat 1 lalu 2, dan `active_device_id` = perangkat 2, kedua baris `devices` tetap ada. B memanggil `claim_device` pada usaha A: `test.fails`. B membaca 0 baris `employees` milik A. Karyawan tanpa `pin_hash`: `test.fails`.

- [ ] **Step 2: Jalankan** `bash tests/run.sh`. Diharapkan gagal: `function claim_device(...) does not exist`.

- [ ] **Step 3: Tulis `0003_staff.sql`.** `claim_device` memakai `security invoker` supaya RLS tetap berlaku, dan `raise exception` bila `not owns_business(b)`. Foreign key `(active_device_id, id) references devices(id, business_id)`. Karyawan dinonaktifkan, tidak dihapus.

- [ ] **Step 4: Jalankan** `bash tests/run.sh`. Diharapkan lulus.

- [ ] **Step 5: Commit** `feat: employees and cashier device`

### Task 4: Transaksi

**Files:**
- Create: `supabase/migrations/0004_sales.sql`
- Test: `tests/04_sales.sql`

**Interfaces:**
- Consumes: `products`, `product_variants`, `employees`, `devices`
- Produces:
  - `sales(id, business_id, device_id, employee_id null /* null = pemilik */, receipt_no text, sold_at timestamptz, subtotal bigint, discount bigint default 0, tax_rate numeric(5,2), tax_inclusive bool, tax_amount bigint, total bigint, note text, voided_at timestamptz, void_reason text, unique(id,business_id))`; `receipt_no` diindeks, tidak unik
  - `sale_items(id, business_id, sale_id, product_id, variant_id null, name text, qty numeric(12,3), unit_price bigint, unit_cost bigint, discount bigint default 0, line_total bigint)`
  - `payments(id, business_id, sale_id, method text, amount bigint, received bigint, change bigint default 0, confirmed_at timestamptz)`
- `receipt_no` dibentuk di HP: `<4 karakter awal device id>-<yyMMdd>-<urutan 4 digit>`.
- Keranjang dan pesanan tersimpan hanya ada di HP. Baris `sales` dibuat saat sudah dibayar.

- [ ] **Step 1: Tulis test yang gagal.** Dengan satu penjualan: qty `0.5`, `unit_price 15000`, `line_total 7500`. Assert:

```sql
-- kirim ulang identik (upsert) tidak error dan tidak dobel
insert into sales select * from sales on conflict (id) do update set total = excluded.total;
insert into sale_items select * from sale_items on conflict (id) do update set qty = excluded.qty;
do $$ begin assert (select count(*) from sales)=1 and (select count(*) from sale_items)=1; end $$;
-- isi tidak boleh berubah
select test.fails($q$ update sales set total = 1 $q$);
select test.fails($q$ update sale_items set qty = 2 $q$);
select test.fails($q$ update payments set amount = 1 $q$);
select test.fails($q$ delete from sales $q$);
-- batal wajib beralasan, dan tidak bisa dibatalkan balik
select test.fails($q$ update sales set voided_at = now() $q$);
update sales set voided_at = now(), void_reason = 'salah input';
select test.fails($q$ update sales set voided_at = null, void_reason = null $q$);
```

Tambahkan assert: `method = 'kartu'` ditolak; `qty = 0` ditolak; `line_total` yang bukan `round(qty*unit_price) - discount` ditolak; produk yang sudah terjual tetap bisa diisi `archived_at`; penjualan dari perangkat 1 setelah `claim_device` ke perangkat 2 diterima.

- [ ] **Step 2: Jalankan** `bash tests/run.sh`. Diharapkan gagal: `relation "sales" does not exist`.

- [ ] **Step 3: Tulis `0004_sales.sql`.** RLS seperti Task 2, `revoke delete`. `method in ('tunai','qris')`. Aturan tidak berubah memakai trigger berikut, karena upsert ulang harus tetap lolos:

```sql
create function guard_immutable() returns trigger language plpgsql as $$
begin
  if to_jsonb(new) = to_jsonb(old) then return new; end if;
  if tg_table_name = 'sales' and old.voided_at is null
     and new.voided_at is not null and coalesce(trim(new.void_reason),'') <> ''
     and (to_jsonb(new) - 'voided_at' - 'void_reason')
       = (to_jsonb(old) - 'voided_at' - 'void_reason')
  then return new; end if;
  raise exception 'transaksi tidak boleh diubah';
end $$;
```

Pasang `before update` pada ketiga tabel. Tabel ini tidak punya `updated_at`. Bila HP mengirim ulang versi belum batal setelah web membatalkan, server menolak; rencana 3 harus mencatat penolakan itu, bukan menahan antrean.

- [ ] **Step 4: Jalankan** `bash tests/run.sh`. Diharapkan lulus.

- [ ] **Step 5: Commit** `feat: immutable sales with void`

### Task 5: Stok

**Files:**
- Create: `supabase/migrations/0005_stock.sql`
- Test: `tests/05_stock.sql`

**Interfaces:**
- Produces: `stock_movements(id, business_id, product_id, variant_id null, qty numeric(12,3) /* masuk +, keluar - */, reason text, sale_id null, note text, created_at timestamptz)`
- Produces: view `stock_balances(business_id, product_id, variant_id, qty)` dengan `security_invoker = true`
- Kontrak klien: penjualan menulis baris `reason='jual'` per item; baris `reason='batal'` dibuat server saat penjualan dibatalkan, klien tidak boleh mengirimnya. Hanya bila `stock_enabled` dan `track_stock`.

- [ ] **Step 1: Tulis test yang gagal.** Assert: `masuk 1`, lalu dua kali `jual -1`, saldo `-1`. `batal +1`, saldo `0`. `qty = 0` ditolak. `reason = 'lain'` ditolak. `update` qty ditolak, upsert identik lolos. B membaca 0 baris dari `stock_balances` milik A.

- [ ] **Step 2: Jalankan** `bash tests/run.sh`. Diharapkan gagal: `relation "stock_movements" does not exist`.

- [ ] **Step 3: Tulis `0005_stock.sql`.** `reason in ('masuk','penyesuaian','jual','batal')`. Pakai `guard_immutable()`, `revoke delete`, RLS seperti Task 2. Tanpa constraint saldo tidak negatif.

- [ ] **Step 4: Jalankan** `bash tests/run.sh`. Diharapkan lulus.

- [ ] **Step 5: Commit** `feat: stock ledger`

### Task 6: Pasang ke Supabase

Butuh pemilik: akun Supabase, satu proyek gratis, dan `supabase` CLI di komputer yang menjalankan.

**Files:**
- Create: `supabase/migrations/0006_platform.sql`, `docs/setup-supabase.md`

**Interfaces:**
- Produces: bucket privat `qris`; berkas di `<business_id>/qris.<ext>`; `businesses.qris_path` menyimpan jalurnya
- Produces: publikasi `powersync` berisi semua tabel `public` dari Task 1 sampai 5

- [ ] **Step 1: Tulis `0006_platform.sql`.** Bucket `qris` maksimal 2 MB, `image/png` dan `image/jpeg`. Policy `storage.objects`: hanya bila `owns_business((storage.foldername(name))[1]::uuid)`. `create publication powersync for table` kesebelas tabel: `businesses, categories, units, products, product_variants, employees, devices, sales, sale_items, payments, stock_movements`. `run.sh` melewati file ini karena skema `storage` tidak ada di Postgres biasa.

- [ ] **Step 2: Pasang.** `supabase link`, lalu `supabase db push`. Diharapkan keenam migrasi tercatat terpasang.

- [ ] **Step 3: Tutup pendaftaran.** Di pengaturan Auth, matikan pendaftaran pengguna baru. Buat satu akun pemilik dari dashboard Supabase. Kata sandi diisi pemilik sendiri dan tidak disimpan di repo.

- [ ] **Step 4: Verifikasi di proyek asli.** Pendaftaran akun baru lewat API ditolak. Buat akun uji kedua dari dashboard; dengan sesinya, baca `businesses` dan unduh berkas QRIS akun pemilik; keduanya harus kosong atau ditolak. Hapus akun uji.

- [ ] **Step 5: Tulis `docs/setup-supabase.md`** berisi langkah di atas dan perintah ekspor mingguan `supabase db dump --data-only -f backup-<tanggal>.sql`. Simpan hasil ekspor di luar repo.

- [ ] **Step 6: Commit** `feat: qris storage and sync publication`
