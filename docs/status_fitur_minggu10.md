# Status Fitur, Integrasi, & Kendala — SIHADIR (Minggu 10)

Dokumen ini melengkapi **Output Wajib Minggu 10** (*Daftar fitur selesai & belum selesai, integrasi awal antarmodul/API, serta catatan kendala dan rencana perbaikan*).

---

## 1. Integrasi Antarmodul & API

Seluruh modul berkomunikasi melalui REST API JSON (`backend_server` port `5000`):
- **`mobile_siswa` → `backend_server`**:
  - `GET /api/config`, `GET /api/public/kelas`, `GET /api/public/siswa`
  - `POST /api/device/status`, `POST /api/device/register`, `POST /api/device/summary`
  - `POST /api/absen`, `POST /api/riwayat`, `POST /api/izin/ajukan`, `POST /api/izin/saya`
- **`web_dashboard` → `backend_server`** *(Authorization: Bearer JWT)*:
  - `POST /api/login`, `POST /api/reset/request`, `POST /api/reset/confirm`, `GET /api/me`
  - `GET /api/rekap`, `GET /api/rekap/bulanan`, `GET /export/rekap.pdf`, `GET /export/rekap.xlsx`
  - `GET /api/izin`, `POST /api/izin/staff`, `PUT /api/izin/<id>`, `POST /api/admin/alpa`
  - `GET/POST/PUT/DELETE /api/admin/<students|kelas|users>`, `POST /api/admin/import`
  - `GET/PUT /api/admin/pengaturan`, `GET /api/admin/qr`, `POST /api/admin/qr/regenerate`
  - `GET/POST/DELETE /api/admin/holidays`, `GET /api/admin/db`, `POST /api/admin/db/toggle`, `POST /api/admin/db/sync`
  - `POST /api/admin/supabase/push`, `POST /api/admin/supabase/pull`, `GET /api/admin/backup`, `POST /api/admin/restore`
  - `GET /api/admin/log`, `GET /api/wali`

---

## 2. Daftar Fitur Selesai vs Belum Selesai

| Kategori | Fitur | Status |
|---|---|---|
| **FR-01** | Login Guru/BK/Admin/Wali (JWT HS256, lockout 5x, reset WA + rate limit) | **Selesai** |
| **FR-02** | Data Master Siswa/Kelas/Pengguna, Impor CSV/Excel, Reset Perangkat, Hari Libur/Kerja | **Selesai** |
| **FR-03** | Absen QR + GPS tanpa login, Hardware ID, Masuk & Pulang, Rotasi QR 1x pakai | **Selesai** |
| **FR-04** | Rekap Harian & Bulanan (per jurusan Guru, lintas jurusan BK), Ekspor PDF & Excel | **Selesai** |
| **FR-05** | Notifikasi WhatsApp (Generik, Baileys, OpenWA, Convia) ke wali & guru wali | **Selesai** *(mode simulasi jika URL kosong)* |
| **FR-06** | Pengajuan Izin/Sakit (siswa & staf), persetujuan guru, Proses Alpa otomatis lewati izin/libur | **Selesai** |
| **NFR-01..03** | AES-256-GCM, SHA-256, Multi-Node Failover, Supabase Push/Pull, Backup/Restore JSON | **Selesai** |
| **Produksi** | GPS Hardware otomatis (`geolocator`) di HP, Uji Beban 100 user, Deployment HTTPS, UAT | **Belum / Tahap Minggu 11–13** |

---

## 3. Catatan Kendala & Rencana Perbaikan

1. **Kendala Jaringan / Sertifikat TLS Lokal**:
   - *Kendala*: Proxy/TLS lokal memblokir akses ke `pub.dev` dan GitHub Schannel.
   - *Penanganan*: Menggunakan `--no-pub` / `--offline` dengan package cache lokal dan `git config http.sslBackend openssl`.
2. **Pemindai Kamera QR di Desktop**:
   - *Kendala*: `mobile_scanner` hanya aktif di Android/iOS/macOS, tidak di Windows.
   - *Penanganan*: Menampilkan *viewfinder* preview kamera di desktop beserta input token QR dan preset koordinat GPS untuk pengujian cepat.
3. **Kesiapan Produksi**:
   - *Rencana*: Menambahkan uji beban 100 scan bersamaan (`NFR-06`), panduan deployment HTTPS & build APK (`Minggu 12`), serta skenario UAT SMKN 7 Surabaya (`Minggu 13`).
