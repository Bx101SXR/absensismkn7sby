# Panduan Deployment, Konfigurasi, & Hasil Smoke Test — SIHADIR (Minggu 12)

Dokumen ini merupakan **Output Wajib Minggu 12** (*Aplikasi pada lingkungan deployment, bukti akses, dokumentasi konfigurasi, hasil smoke test, dan catatan kendala deployment*).

---

## 1. Lingkungan Deployment & Bukti Akses

- **Repositori Sumber**: `https://github.com/Bx101SXR/absensismkn7sby.git`
- **Akses Lokal / LAN Uji Coba**:
  - Backend REST API: `http://localhost:5000` (atau `http://<IP-Server>:5000` di jaringan sekolah)
  - Web Dashboard (Chrome / Edge): `http://localhost:8080` (atau static bundle di `web_dashboard/build/web/`)
  - Aplikasi Siswa: `mobile_siswa/build/windows/x64/runner/Release/sihadir_siswa.exe` (Windows) / APK Android

---

## 2. Dokumentasi Konfigurasi & Langkah Deployment

### A. Backend Server (`backend_server`)
1. **Build executable produksi** (opsional) atau jalankan langsung dengan Dart:
   ```powershell
   cd backend_server
   dart compile exe bin/server.dart -o sihadir_server.exe
   # Pastikan sqlite3.dll berada di folder yang sama pada Windows
   ```
2. **Konfigurasi Variabel Lingkungan**:
   - `PORT=5000` *(default `5000`)*
   - `SIHADIR_DATA=C:\path\to\sihadir_data` *(folder database & kunci AES/JWT)*
   - `SSL_CERT` & `SSL_KEY`: path ke sertifikat TLS (`.pem`) agar `backend_server` otomatis berjalan di mode **HTTPS** (`HttpServer.bindSecure`).
   - Alternatif HTTPS: gunakan reverse proxy (**Nginx**, **Caddy**, atau **Cloudflare Tunnel**) di depan port `5000`.
3. **Konfigurasi Layanan Eksternal (via Dashboard Admin → Pengaturan & QR)**:
   - **WhatsApp Gateway**: pilih provider (`Generik`, `Baileys`, `OpenWA`, atau `Convia`), isi URL & Token gateway.
   - **Supabase**: isi `Supabase URL` dan `Supabase API Key` untuk sinkronisasi Push/Pull.

### B. Deploy Cloud Gratis 24/7 (Render.com + Supabase + Cloudflare Pages + UptimeRobot)
1. **Siapkan Database di Supabase (Gratis)**:
   - Buat project di `https://supabase.com` → salin **Project URL** (`SUPABASE_URL`) dan **Service Role / Anon Key** (`SUPABASE_KEY`).
   - Pastikan tabel (`users`, `kelas`, `students`, `settings`, `attendance`, `holidays`, `leaves`, `rejections`, `notifs`, `resets`) dibuat di Supabase SQL Editor.
2. **Deploy Backend ke Render.com (Gratis via `render.yaml` & `Dockerfile`)**:
   - Buka `https://render.com` → **New → Blueprint** → hubungkan ke repo `Bx101SXR/absensismkn7sby`.
   - Render otomatis membaca `render.yaml` dan `backend_server/Dockerfile`.
   - Isi Environment Variables: `SUPABASE_URL`, `SUPABASE_KEY`, (dan opsional `WA_PROVIDER`, `WA_GATEWAY_URL`, `WA_GATEWAY_TOKEN`). `AES_KEY` & `JWT_KEY` otomatis dibuat tetap oleh Render agar enkripsi/token tidak berubah saat container restart.
   - Saat server menyala, backend otomatis melakukan **Pull dari Supabase** dan setiap perubahan data otomatis di-mirror ke Supabase.
3. **Jaga Server Tetap Aktif (UptimeRobot Gratis)**:
   - Daftar gratis di `https://uptimerobot.com` → buat monitor HTTP ke `https://<nama-app>.onrender.com/health` setiap 5 menit agar server tidak tidur di jam sekolah.
4. **Deploy Web Dashboard ke Cloudflare Pages (Gratis)**:
   - Build static web dengan URL backend Render:
     ```powershell
     cd web_dashboard
     flutter build web --no-pub --release --dart-define=API_URL=https://<nama-app>.onrender.com
     ```
   - Unggah folder `web_dashboard/build/web` ke **Cloudflare Pages** (atau GitHub Pages).
5. **Build APK Android Siswa**:
   ```powershell
   cd mobile_siswa
   flutter build apk --release --dart-define=API_URL=https://<nama-app>.onrender.com
   ```

### C. Web Dashboard (`web_dashboard`) — Manual / Lokal
1. **Build static web produksi**:
   ```powershell
   cd web_dashboard
   flutter build web --no-pub --release
   ```
2. Hasil build di `web_dashboard/build/web/` dapat di-deploy ke **Nginx**, **Cloudflare Pages**, **Vercel**, atau **Firebase Hosting**.
3. Pastikan `DashboardApi.defaultUrl` di `lib/services/dashboard_api.dart` diarahkan ke domain HTTPS backend produksi sebelum build.

### D. Aplikasi Mobile Siswa (`mobile_siswa` — Android) — Manual / Lokal
1. Arahkan `StudentApi.defaultUrl` di `mobile_siswa/lib/services/student_api.dart` ke domain HTTPS backend produksi.
2. Build APK rilis untuk distribusi ke HP Android siswa:
   ```powershell
   cd mobile_siswa
   flutter build apk --release
   ```
   Output APK: `mobile_siswa/build/app/outputs/flutter-apk/app-release.apk`.

---

## 3. Hasil Smoke Test (`backend_server/tool/smoke_test.dart`)

Untuk memverifikasi lingkungan deployment (baik lokal maupun target URL via `SIHADIR_URL=https://...`), jalankan:
```powershell
cd backend_server
dart run tool/smoke_test.dart
```

**Hasil Eksekusi Aktual**:
```text
=== SIHADIR SMOKE TEST (http://127.0.0.1:12204) ===
[PASS] GET /api/config -> SMKN 7 Surabaya (cutoff 07:00)
[PASS] GET /api/public/kelas -> 3 kelas
[PASS] POST /api/login (admin) -> JWT diterima
[PASS] GET /api/admin/qr -> SIHADIR-69837e51ac40469d
[PASS] GET /api/admin/db -> active=lokal (5 nodes)
[PASS] GET /api/rekap -> 10 siswa
=== SMOKE TEST SELESAI: SEMUA CHECK LULUS ===
```

---

## 4. Catatan Kendala Deployment & Penanganannya

| No | Kendala Deployment | Penanganan |
|---|---|---|
| 1 | `flutter run -d chrome` gagal dengan *Chrome exited with code 0* saat Chrome sudah terbuka | Gunakan `flutter run --no-pub -d web-server --web-port 8080` atau host hasil `flutter build web` |
| 2 | Proxy & sertifikat TLS jaringan lokal memblokir `pub.dev` dan GitHub Schannel | Jalankan Flutter dengan `--no-pub` / `--offline`, set `NO_PROXY=127.0.0.1,localhost`, dan `git config http.sslBackend openssl` |
| 3 | `sqflite_common_ffi` membutuhkan `sqlite3.dll` di Windows | Sertakan `sqlite3.dll` di folder kerja `backend_server` atau sejajar dengan `sihadir_server.exe` |
| 4 | Kamera `mobile_scanner` & GPS Android butuh izin eksplisit | Sudah ditambahkan `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, dan `INTERNET` di `AndroidManifest.xml` |
