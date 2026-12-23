-- SIHADIR — tambah kolom password (hash) ke tabel students di Supabase.
-- Jalankan sekali di Supabase: Dashboard -> SQL Editor -> New query -> Run.
-- Aman diulang (IF NOT EXISTS).
--
-- Catatan:
-- * Password siswa disimpan sebagai HASH (PBKDF2), bukan teks biasa.
-- * Backend otomatis menambah kolom ini di SQLite lokal (migrasi otomatis),
--   tetapi di Supabase kolomnya harus dibuat manual dengan skrip ini.
-- * Untuk siswa lama yang pw_hash-nya NULL, password awal = NISN
--   (kolom `nis`). Siswa dapat menggantinya lewat menu "Ganti Password" di app.

alter table public.students
  add column if not exists pw_hash text;
