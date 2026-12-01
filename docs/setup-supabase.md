# Setup Supabase

1. Buka proyek, pilih **SQL Editor**, buat query baru.
2. Tempel seluruh isi `supabase/setup.sql`, lalu **Run**. Jalankan sekali saja.
   Sesudahnya jalankan `supabase/update-foto.sql` dengan cara yang sama.
3. Di pengaturan **Authentication** (General configuration), matikan **Allow new users to sign up**, lalu simpan.
4. Di **Authentication > Users**, tambahkan satu pengguna (akun pemilik).
5. Periksa **Table Editor**: ada 11 tabel. Di **Storage**: ada bucket `qris` yang tidak publik.

Jangan menaruh kata sandi atau `service_role` key di repo atau chat.

## Cadangan mingguan

    supabase db dump --data-only -f backup-<tanggal>.sql

Simpan hasilnya di luar repo.

## Catatan

Skema dipasang lewat SQL Editor, jadi riwayat migrasi Supabase CLI belum terisi.
Sebelum memakai `supabase db push`, tandai migrasi 0001 sampai 0009 sebagai terpasang dengan `supabase migration repair`.
