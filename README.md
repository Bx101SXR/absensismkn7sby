# SIHADIR — Sistem Monitoring Absensi Siswa (QR Code + GPS)

Implementasi Capstone Project **SIHADIR** untuk mitra **SMKN 7 Surabaya** menggunakan arsitektur **Client–Server 100% Dart & Flutter**.

---

## Struktur Proyek

```text
sihadir_system/
├── backend_server/       # Dart REST API Server, Multi-Node SQLite/Supabase, AES-256-GCM, SHA-256, JWT
├── mobile_siswa/         # Aplikasi Flutter Siswa (Android/Windows) — tanpa login, Hardware ID, QR + GPS
├── web_dashboard/        # Dashboard Web Flutter (Chrome/Edge) — Guru, BK, Admin, Wali Murid
├── docs/                 # Paket Desain Sistem, Slide Presentasi, Catatan Dosen, Status Fitur
├── run_all.bat           # Peluncur otomatis Backend + Web Dashboard + Aplikasi Siswa (Windows)
└── run_all.ps1
```

---

## Skema Basis Data (Multi-Node SQLite & Supabase)

Setiap node (`lokal`, `cloud1`..`cloud4`) menyimpan tabel berikut dengan kolom `id`, `deleted`, `updated_at`, dan `row_hash` (**SHA-256**):

1. `users`: `username`, `pw_hash` (PBKDF2), `role` (`admin`/`guru`/`bk`/`wali`), `jurusan`, `name`, `phone` *(AES-256-GCM)*, `student_id`, `active`
2. `kelas`: `name`, `jurusan`, `active`
3. `students`: `nis`, `name`, `kelas`, `jurusan`, `absen_no`, `wali_name`, `wali_phone` *(AES-256-GCM)*, `guruwali_name`, `guruwali_phone` *(AES-256-GCM)*, `device_id`, `active`
4. `settings`: `value` (`school_name`, `school_lat`, `school_lng`, `radius_m`, `cutoff`, `checkout_time`, `workdays`, `qr_token`, `wa_provider`, `wa_gateway_url`, `wa_gateway_token`, `supabase_url`, `supabase_key`)
5. `attendance`: `student_id`, `date`, `time`, `checkout_time`, `status`, `lat` *(AES-256-GCM)*, `lng` *(AES-256-GCM)*, `distance`, `device_id`
6. `holidays`: `date`, `name`, `active`
7. `leaves`: `student_id`, `date`, `type`, `reason`, `status`, `decided_by`
8. `rejections`: `student_id`, `device_id`, `reason`, `ts`, `lat` *(AES-256-GCM)*, `lng` *(AES-256-GCM)*
9. `notifs`: `student_id`, `kind`, `to_name`, `to_phone` *(AES-256-GCM)*, `message`, `status`, `ts`
10. `resets`: `username`, `token`, `used`

---

## Cara Menjalankan Aplikasi

### Opsi 1 — Otomatis (Windows)
Klik dua kali **`run_all.bat`** di folder root proyek. Skrip akan menjalankan:
1. `backend_server` di `http://localhost:5000`
2. `web_dashboard` di `http://localhost:8080` (terbuka di browser)
3. `mobile_siswa` di Windows Desktop

### Opsi 2 — Manual per Komponen
1. **Backend Server**:
   ```powershell
   cd backend_server
   dart run bin/server.dart
   ```
   *(Untuk HTTPS produksi, set variabel lingkungan `SSL_CERT` dan `SSL_KEY`.)*
2. **Web Dashboard (Chrome / Edge)**:
   ```powershell
   cd web_dashboard
   flutter run --no-pub -d web-server --web-port 8080
   ```
   Lalu buka `http://localhost:8080`.
3. **Aplikasi Mobile Siswa (Android / Windows)**:
   ```powershell
   cd mobile_siswa
   flutter run --no-pub -d android   # atau -d windows
   ```

### Akun Demo Default
| Peran | Username | Kata Sandi |
|---|---|---|
| Admin | `admin` | `admin123` |
| Guru RPL | `guru_rpl` | `guru123` |
| Guru TKJ | `guru_tkj` | `guru123` |
| Guru BK | `bk` | `bk12345` |
| Wali Murid | `wali` | `wali123` |

---

## Pengujian Otomatis
```powershell
cd backend_server
dart test
```
Menjalankan pengujian end-to-end REST API (FR-01 s.d. FR-06, rotasi QR sekali pakai, masuk/pulang, hari libur, rekap bulanan, dan Backup/Restore JSON).

---

## Dokumentasi Lanjutan
- [Indeks Dokumentasi (`docs/README.md`)](docs/README.md)
- [Paket Desain Sistem (`docs/paket_desain_sistem.md`)](docs/paket_desain_sistem.md)
- [Slide Presentasi & Catatan Dosen (`docs/slide_presentasi_capstone.md`)](docs/slide_presentasi_capstone.md)
