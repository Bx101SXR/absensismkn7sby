# Laporan Pengujian, Bug, & Status Kebutuhan — SIHADIR (Minggu 11)

Dokumen ini merupakan **Output Wajib Minggu 11** untuk sistem **SIHADIR (`backend_server` + `mobile_siswa` + `web_dashboard`)**.

---

## 1. Versi Aplikasi Terintegrasi
- **Backend**: `backend_server` (Dart REST API, Multi-Node SQLite + Supabase REST API, AES-256-GCM, SHA-256, PBKDF2, JWT HS256).
- **Aplikasi Siswa**: `mobile_siswa` (Flutter Android/Windows, tanpa login, Hardware ID, Camera Viewfinder QR, preset GPS, status hari ini & bulan ini).
- **Dashboard Web**: `web_dashboard` (Flutter Web Chrome/Edge, Login + Reset Password, Sidebar Admin Panel, Rekap Harian & Bulanan, Ekspor PDF/Excel, Izin/Sakit, Hari Libur, Backup/Restore JSON, Halaman Anak Saya Wali Murid).

---

## 2. Test Case dan Hasil Pengujian (`dart test -j 1` & `flutter analyze`)

| ID Uji | Skenario Pengujian | Hasil yang Diharapkan | Hasil Aktual | Status |
|---|---|---|---|---|
| **UT-01..07** | Scan QR valid/kedaluwarsa, dalam/luar radius, anti-mock, Hardware ID binding, anti-titip absen | Hadir/Terlambat tercatat; QR lama/luar radius/mock/titip absen ditolak | Diuji di `server_test.dart` | **Lulus** |
| **UT-08..09** | Isolasi jurusan Guru vs lintas jurusan BK, serta CRUD Data Master Admin | Guru hanya melihat jurusannya; BK melihat semua jurusan | Diuji di `server_test.dart` | **Lulus** |
| **UT-10..11** | Proses Alpa & pengecualian siswa Izin/Sakit disetujui serta Hari Libur | Alpa dilewati pada hari libur & siswa izin disetujui | Diuji di `server_test.dart` | **Lulus** |
| **UT-14** | Kontrol akses peran (Non-Admin mencoba endpoint Admin) | HTTP 403 Akses ditolak | Diuji di `server_test.dart` | **Lulus** |
| **Fitur Baru** | Rotasi QR sekali pakai, Absen Masuk & Pulang (`checkout_time`), Rekap Bulanan, Backup/Restore JSON | QR berputar setelah 1 siswa absen; data kelas/jurusan siswa tetap | Diuji di `server_test.dart` | **Lulus** |
| **NFR-06** | Uji beban **100 scan absensi siswa** pada `backend_server` | Waktu selesai < 3.000 ms (3 detik) | **2.838 ms** (`nfr_load_test.dart`) | **Lulus** |
| **Analisis & Build** | `flutter analyze` & build `web_dashboard` (Web) + `mobile_siswa` (Windows) | 0 error kompilasi | 0 error; build Web & Windows sukses | **Lulus** |

---

## 3. Daftar Bug / Temuan Pengujian & Bukti Perbaikan

| No | Temuan / Bug | Penyebab | Perbaikan & Bukti |
|---|---|---|---|
| 1 | `mobile_siswa` dropdown kelas/nama kosong & Pengaturan QR/DB kosong | `bin/server.dart` sempat tertimpa saat merge sehingga tidak memanggil `SihadirHttpHandler` | Mengembalikan `bin/server.dart` ke `SihadirService` + `SihadirHttpHandler` (commit `002a683`) |
| 2 | Error `Bad state: No element` saat login sebagai `wali` | `web_dashboard` belum memiliki menu & halaman khusus peran `wali` | Menambahkan menu **Anak Saya** & `_WaliPage` serta pengaman `menuItems.isEmpty` (commit `84a5442`) |
| 3 | Tidak ada tombol Logout di aplikasi siswa & drawer dashboard | Drawer tidak tertutup saat logout & aplikasi siswa belum memiliki reset sesi lokal | Menambahkan tombol **Keluar** di dashboard & `resetDeviceSession()` di `mobile_siswa` |
| 4 | Uji beban 100 scan awal memakan waktu **5.690 ms** (> 3.000 ms) | Replikasi `push()` ke `cloud1..4` berjalan sekuensial | Memparalelkan `push()` dengan `Future.wait(...)` di `multi_node_store.dart` sehingga turun menjadi **2.838 ms** |

---

## 4. Pembaruan Status Kebutuhan / Backlog

- **FR-01 s.d. FR-06**: **100% Selesai** dan terverifikasi via REST API.
- **NFR-01, NFR-02, NFR-03, NFR-04, NFR-05, NFR-06, NFR-07, NFR-09**: **Selesai** dan teruji.
- **Backlog Tahap Selanjutnya (Minggu 12–13)**: Deployment HTTPS + build APK Android (`Minggu 12`) dan UAT lapangan di SMKN 7 Surabaya (`Minggu 13`).
