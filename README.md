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
5. `attendance`: `student_id`, `date`, `time`, `checkout_time`, `status`, `lat` *(AES-256-GCM)*, `lng` *(AES-256-GCM)*, `distance`, `device_id`, `root_detected`, `mock_location`
6. `holidays`: `date`, `name`, `active`
7. `leaves`: `student_id`, `date`, `type`, `reason`, `status`, `decided_by`
8. `rejections`: `student_id`, `device_id`, `reason`, `ts`, `lat` *(AES-256-GCM)*, `lng` *(AES-256-GCM)*, `root_detected`, `mock_location`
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

---

## WhatsApp Gateway (OpenWA)

SIHADIR menggunakan **OpenWA** (https://github.com/rmyndharis/OpenWA) sebagai gateway WhatsApp self-hosted untuk notifikasi riil (absen masuk/pulang, reset kata sandi, alpa, izin) bukan simulasi. Kode gateway sudah disertakan di folder `openwa_gateway/`.

### Menjalankan semua komponen (termasuk OpenWA)
Windows:
```
run_all.bat
```
atau
```
.\run_all.ps1
```

Skrip akan:
1. `npm install` + `npm run build` di `openwa_gateway/` (perti kali)
2. Menyalakan OpenWA di `http://localhost:2785`
3. Menyalakan Backend SIHADIR di `http://localhost:5000`
4. Menyalakan Dashboard Web di `http://localhost:8080`
5. Menyalakan Aplikasi Siswa (Windows)

### Setup sesi OpenWA
Setelah gateway nyala, buka di browser:
- `http://localhost:2785` — dashboard OpenWA (buat API key)
- Atau via SIHADIR: **Pengaturan** → isi `Provider: openwa`, `URL Gateway: http://localhost:2785`, `Session ID`, `Session Name`, dan `Token Gateway` (API key dari OpenWA).

Di SIHADIR backend, endpoint admin OpenWA tersedia:
- `POST /api/admin/openwa/session` — buat sesi baru
- `POST /api/admin/openwa/session/{id}/start` — mulai sesi & tampilkan QR
- `GET /api/admin/openwa/session/{id}/qr` — ambil kode QR (dipindai WhatsApp)
- `GET /api/admin/openwa/session/{id}` — cek status koneksi

Catatan: gunakan nomor WhatsApp khusus (bukan primer) untuk menghindari pemblokiran akun.

### Alternatif: Convia
Selain OpenWA, SIHADIR mendukung **Convia** (https://convia.id/) sebagai gateway WhatsApp alternatif. Pilih `Provider: convia` di **Pengaturan**, lalu isi:
- `URL Gateway` — endpoint Convia (contoh: `https://api.convia.id/api/v1/public`)
- `Token Gateway` — Bearer token Convia
- `Convia Phone Number ID` — ID nomor telepon WhatsApp yang terdaftar di Convia

Backend akan menyesuaikan format payload dan header otomatis menurut provider yang dipilih (`openwa`, `convia`, atau `wati`).

---

## Anti Palsu Lokasi & Deteksi Root (Aplikasi Siswa)

Sebelum absensi dikirim, aplikasi siswa melakukan pemeriksaan integritas lokasi dan perangkat:

- **Anti Fake GPS / Injek Lokasi:** menolak absensi jika sistem menandai lokasi sebagai palsu (`isMock`), opsi "izinkan lokasi palsu" aktif di Android, aplikasi pemalsu lokasi terpasang, atau stempel waktu lokasi terlalu lama (indikasi replay/rekaman lokasi).
- **Anti Injek Lokasi dari Klien:** server memvalidasi flag lokasi yang dikirim aplikasi dan menolak absensi jika injeksi terdeteksi.
- **Deteksi Root:** pemeriksaan binary `su`, build tags `test-keys`, dan aplikasi manajemen root (Magisk, SuperSU, Xposed, dst).

**Konsekuensi pelanggaran:**
- Lokasi palsu/injek → absensi **ditolak**, dicatat ke tabel `rejections`, dan pemberitahuan WhatsApp dikirim ke **orang tua (wali), guru walikelas, dan BK**.
- Perangkat **di-root** → absensi tetap dicatat, tetapi pemberitahuan peringatan keamanan dikirim ke **orang tua, BK, dan guru**, dan status `root_detected` disimpan pada catatan absensi.

Semua peristiwa dicatat di backend dan tersedia melalui `GET /api/admin/log` (rejections & notifs) bagi admin dan BK.

---

## Anti Reverse Engineering (Aplikasi Siswa)

Build rilis aplikasi siswa dilapis perlindungan reverse engineering agar bongkar aplikasi (manual atau via AI) lebih sulit. Skrip build berada di `flutter_app/build_release.bat` (Windows Batch) dan `flutter_app/build_release.ps1` (PowerShell). Keduanya build APK **dan** AppBundle, lalu mencetak SHA-256 sidik jari sertifikat signing setelah build selesai.

### 1. Obfuscasi Flutter (`--obfuscate` + `--split-debug-info`)

Build rilis dijalankan dengan:

```sh
flutter build apk --release --obfuscate --split-debug-info=<path-ke-simbol>
flutter build appbundle --release --obfuscate --split-debug-info=<path-ke-simbol>
```

- `--obfuscate` menyamarkan symbol Dart di bintang binary (nama fungsi/kelas tidak terbaca jelas).
- `--split-debug-info` memisahkan informasi debug/symbol ke folder eksternal yang disimpan aman dan **tidak** dikirim ke pengguna. Gunakan folder ini untuk symbolisasi stack trace crash (mis. dari Google Play Console).
- Simpan folder simbol per versi rilis dan jangan sampai hilang; tanpa folder ini stack trace crash tidak bisa simbolisasi kembali.

### 2. Pengcofingan R8 + ProGuard (`minifyEnabled true`)

Di `android/app/build.gradle`, build type release sudah mengaktifkan:

- `minifyEnabled true` — R8 menyusutkan dan menyamarkan bytecode.
- `proguardFiles getDefaultProguardFile('proguard-android.txt'), 'proguard-rules.pro'`
- `android/app/proguard-rules.pro` mempertahankan class Flutter, AndroidX, serta helper native (`MainActivity`, `SecurityNative`) agar R8 tidak merusak engine/plugin dan MethodChannel keamanan tetap berfungsi.

### 3. Penguncian Manifest Android

`AndroidManifest.xml` sudah di-hardening:

- `android:allowBackup="false"` + `android:fullBackupContent="false"` — mencegah cadangan data aplikasi via `adb backup`.
- `android:dataExtractionRules="@xml/data_extraction_rules"` — batas ekstraksi data aplikasi (Android 12+).
- `android:usesCleartextTraffic="false"` — paksa HTTPS; tidak ada traffic HTTP plaintext.
- Activity `android:secure="true"` (FLAG_SECURE) — mencegah tangkapan layar dan rekaman layar.
- Tidak ada `android:debuggable="true"` — build rilis bukan debuggable.

### 4. Anti-tamper native via MethodChannel

Sisi native Android (`MainActivity`) diekspose ke Dart melalui MethodChannel `sihadir/security`:

- `isDebuggable()` — membaca `PackageManager.FLAG_DEBUGGABLE`; bernilai `true` jika build dapat di-debug.
- `signatureHash()` — SHA-256 hex digest dari sertifikat pertama yang menandatangani APK.

Dart (`lib/services/security_service.dart`) memanggil keduanya di `assertDeviceIntegrity()` dan menolak aplikasi jika build debuggable atau tanda tangan tidak cocok dengan `kExpectedSignatureHash` (deteksi build ulang/repacked).

### 5. Penolakan mode debug di Dart

`SecurityService.assertReleaseMode()` melempar `StateError` jika `kDebugMode` true — aplikasi dilarang dijalankan dalam mode debug; build rilis wajib.

### 6. Certificate pinning (opsional)

Certificate pinning belum diaktifkan secara default. Untuk mengaktifkan:

1. Tambahkan paket klien HTTP yang mendukung pinning di `pubspec.yaml`.
2. Pasang SHA-256 hash sertifikat backend (SPKI/cert hash) di klien HTTP.
3. Terapkan pada setiap permintaan ke backend (mis. di `lib/services/api_service.dart`).

Catatan: pinning dapat gagal koneksi jika sertifikat backend diganti — sediakan hash cadangan dan rencana rotasi.

### 7. Generate keystore release dan isi `kExpectedSignatureHash`

`android/app/build.gradle` saat ini menggunakan `signingConfigs.debug`, jadi build rilis ditandatangani dengan **debug keystore**. Untuk produksi:

1. Generate keystore release:

   ```sh
   keytool -genkey -v -keystore keys/release-keystore.jks -alias release-key -keyalg RSA -keysize 2048 -validity 10000
   ```

   Simpan keystore dan passwordnya dengan aman; **jangan commit ke git** (tambahkan `*.jks` / `*.keystore` ke `.gitignore`).

2. Konfigurasikan `signingConfigs.release` di `android/app/build.gradle` dan gunakan pada `buildTypes.release.signingConfig`.

3. Ambil SHA-256 sidik jari (atau jalankan skrip build rilis di atas, yang mencetaknya otomatis setelah build):

   ```sh
   keytool -list -v -keystore keys/release-keystore.jks -alias release-key
   ```

4. Salin nilai ke `kExpectedSignatureHash` di `lib/services/security_service.dart`:

   ```dart
   const String? kExpectedSignatureHash = 'aabbccddeeff00112233445566778899...';
   ```

   **Penting:** `keytool` mencetak hash huruf besar dengan titik dua (`AB:CD:..`), sedangkan `signatureHash()` native mengembalikan lowercase **tanpa** titik dua. Normalisasikan (lowercase + hapus titik dua) sebelum menyalin. Setelah diatur, hanya build yang ditandatangani dengan keystore yang sama yang diizinkan berjalan.
