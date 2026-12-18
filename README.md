# SIHADIR – Sistem Monitoring Absensi Siswa (QR Code + GPS)
Implementasi Output Minggu 6 / Project Charter (Minggu 4) – Kelompok SIHADIR, mitra SMKN 7 Surabaya.

## Menjalankan (Windows)
1. Pasang Flutter/Dart SDK dan pastikan `dart` serta `flutter` tersedia di PATH.
2. Jalankan `flutter build web --release` di folder `flutter_app`.
3. Klik dua kali `run.bat`, atau jalankan `dart run backend_server/bin/server.dart`.
4. Buka `http://localhost:5000/`.

Akun demo: `admin/admin123` · `guru_rpl/guru123` · `guru_tkj/guru123` · `bk/bk12345` · `wali/wali123`.
**Ganti semua kata sandi sebelum dipakai nyata.** Mode demo (simulasi lokasi di halaman siswa) dimatikan dengan `SIHADIR_DEMO=0`.

Kamera & GPS di browser HP hanya aktif lewat **HTTPS** (atau `localhost`). Untuk uji di HP, pakai tunnel HTTPS
(mis. `cloudflared`/`ngrok`) atau reverse proxy HTTPS. Tanpa kamera, siswa tetap bisa mengetik kode QR.

## Pemetaan ke dokumen
| Kebutuhan | Di program |
|---|---|
| FR-01 login Guru/BK/Admin/Wali, reset kata sandi | `/login`, JWT HS256, hash kata sandi PBKDF2, reset via kode WhatsApp, kunci 5x gagal |
| FR-02 data master | `/master`: siswa, kelas, wali & guru wali, pengguna, impor Excel/CSV; `/pengaturan`: area sekolah (lat/lng/radius) & satu batas jam masuk |
| FR-03 absen QR + GPS tanpa login | `/absen`: scan pertama = pilih nama → tautkan Hardware ID; urutan validasi QR → radius → duplikat → Hadir/Terlambat |
| FR-04 rekap per jurusan, ekspor | `/rekap`: Guru = jurusannya saja, BK = semua; PDF & Excel; daftar terlambat |
| FR-05 notifikasi WhatsApp | ke wali murid & guru wali; isi `WA_GATEWAY_URL` (POST JSON `{to,message}`) – kosong = simulasi |
| FR-06 izin/sakit | siswa mengajukan, guru menyetujui; tombol *Proses Alpa* mengirim notifikasi alpa kecuali izin/sakit disetujui |
| NFR-01 AES-256 | AES-256-GCM untuk no. WhatsApp & koordinat; kunci di folder `keys/` (terpisah dari database) |
| NFR-02 SHA-256 | hash tiap baris; dicek saat push & sinkronisasi; baris rusak tidak disebarkan |
| NFR-03 failover | node `lokal` + `cloud1..4`; matikan `lokal` di `/pengaturan` → otomatis pindah ke node aktif terbaru, pulih = disamakan |
| NFR-05/09 | otorisasi per peran di API; setiap penolakan & kegagalan kirim tercatat |

## Catatan penting – beda dengan rancangan
- **Stack**: aplikasi utama menggunakan Flutter Web, backend REST Dart, dan SQLite multi-node. Siswa memakai aplikasi Flutter; lima database memakai SQLite per node dengan logika push/hash/failover.
- **Hardware ID**: sesuai catatan terbuka di SRS, MAC/IP tidak bisa dibaca di HP modern, jadi dipakai ID acak stabil yang disimpan di browser/aplikasi. Admin dapat mereset perangkat siswa (ganti HP). Menghapus data browser = perlu reset.
- **Lokasi palsu**: dicek akurasi & penanda mock dari klien; deteksi penuh fake-GPS butuh aplikasi native.
- **Nomor WhatsApp & gateway** belum tersambung ke layanan nyata (perlu penyedia gateway).

## Uji
Backend menggunakan Dart test/analyzer dan tidak memerlukan Python.
Fitur yang tersedia: login/reset, master siswa/kelas/pengguna, impor CSV/XLSX, ekspor CSV/XLSX/PDF, absensi QR/GPS, izin/sakit, rekap, WhatsApp, Supabase, failover, dan pemrosesan alpa/siswa tidak aktif.

## Konfigurasi WhatsApp

Notifikasi WA terkirim ke `wali_phone` dan `guruwali_phone` siswa saat absen, izin/sakit, dan reset kata sandi.

### Cara 1: Melalui halaman Pengaturan (admin)
Login sebagai admin → `/pengaturan` → isi:
- **URL Gateway WA** – endpoint gateway, mis. `https://wa-gateway.example.com/send`
- **Token Gateway WA** – token otorisasi gateway

Simpan, lalu coba fitur absen / reset kata sandi. Jika kosong, sistem berjalan dalam **mode simulasi** (tidak benar-benar kirim WA).

### Cara 2: Variabel lingkungan
Tambahkan ke `run.bat` / `run.sh` (atau environment system):

```
WA_GATEWAY_URL=https://wa-gateway.example.com/send
WA_GATEWAY_TOKEN=token-rahasia-anda
```

Variabel lingkungan lebih diutamakan dari pengaturan di database.

### Format nomor
Nomor WhatsApp harus berformat internasional tanpa tanda `+`, mis. `6281234567890`. Pastikan nomor sudah terdaftar di WhatsApp gateway yang digunakan.

### Format payload gateway
Gateway harus terima POST JSON:
```json
{"to": "6281234567890", "message": "Pesan notifikasi SIHADIR"}
```

### Catatan
- Jika gateway tidak tersedia / gagal kirim, status gagal dicatat di tabel `notifs` tapi tidak mengganggu proses absen.
- Untuk produksi, ganti semua kata sandi demo dan gunakan HTTPS.

## Menjalankan Flutter Web sebagai front-end utama (migrasi penuh)
Server Dart menyajikan build Flutter Web dari `flutter_app/build/web`, sehingga `http://<IP-komputer>:5000` langsung membuka aplikasi SIHADIR Flutter (siswa & staf dalam satu aplikasi). Backend Dart menyediakan API yang sama (`/api/*`) tanpa Flask/Python.

Sebelum menjalankan `run.bat` pertama kali, build Flutter Web:

```powershell
# Di folder flutter_app
flutter pub get
flutter build web --release
```

Lalu jalankan `run.bat` (Windows) atau `run.sh` (Linux/Mac) seperti biasa. Flutter Web akan tersedia di:
- `http://localhost:5000/` — komputer itu sendiri
- `http://<IP-komputer>:5000/` — dari ponsel/lain di jaringan yang sama

Catatan:
- Flutter Web menentukan base URL API secara otomatis dari origin yang sama dengan server Dart (same-origin, tanpa masalah CORS). Untuk build native (APK), base URL default adalah emulator Android (`10.0.2.2:5000`); ganti melalui layar **Pengaturan** jika dijalankan di perangkat fisik.
- Scan QR via kamera memerlukan build native. Di Flutter Web, siswa mengetik kode QR secara manual (fitur absensi tetap sama).
- Folder `build/web` dihasilkan oleh `flutter build web` dan sudah diabaikan git (`.gitignore`).
