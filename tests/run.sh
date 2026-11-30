#!/usr/bin/env bash
# Buat ulang database uji, terapkan migrasi, jalankan semua test.
# Pakai: DATABASE_URL=postgresql://user@host:port/pos_test bash tests/run.sh
set -euo pipefail
shopt -s nullglob
cd "$(dirname "$0")/.."
: "${DATABASE_URL:?set DATABASE_URL ke database uji pos_test}"
export PGOPTIONS='-c client_min_messages=warning'
q() { psql "$DATABASE_URL" -X -q -v ON_ERROR_STOP=1 "$@" >/dev/null; }

db=$(psql "$DATABASE_URL" -X -tAc 'select current_database()')
[ "$db" = pos_test ] || { echo "Ditolak: database '$db' bukan pos_test" >&2; exit 1; }

q -c 'drop schema if exists public, auth, test cascade; create schema public'
q -f tests/shim.sql
q -f tests/helpers.sql
for f in supabase/migrations/*.sql; do
  # 0006 butuh skema storage milik Supabase
  case "$f" in *0006_platform.sql) continue ;; esac
  q -f "$f"
done
for f in tests/[0-9]*.sql; do
  echo "test $f"
  q -f "$f"
done
echo "SEMUA TEST LULUS"
