# Dokumen UAT, Daftar Temuan, & Kandidat Rilis — SIHADIR (Minggu 13)

Dokumen ini merupakan **Output Wajib Minggu 13** (*Skenario dan hasil UAT, daftar temuan beserta prioritas, bukti perbaikan temuan utama, serta kandidat rilis stabil*).

---

## 1. Skenario & Formulir UAT Bersama SMKN 7 Surabaya

**Mitra Penguji**: Guru, Guru BK, Admin, Siswa, dan Wali Murid SMKN 7 Surabaya  
**Lingkungan**: `backend_server` + `web_dashboard` (Chrome/Edge) + `mobile_siswa` (Android)

| Kode | Peran Penguji | Skenario UAT | Kriteria Diterima | Hasil Pra-UAT (Internal) | Status Lapangan Mitra |
|---|---|---|---|---|---|
| **UAT-01** | Siswa | Buka aplikasi pertama kali → pilih Kelas & Nama → ketuk **Ini Saya** | Perangkat tertaut ke Hardware ID tanpa login | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-02** | Siswa | Scan QR valid di dalam radius sekolah sebelum jam masuk (`07:00`) | Status **Hadir** tercatat & QR langsung berganti baru | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-03** | Siswa | Scan QR valid setelah jam masuk (`> 07:00`) | Status **Terlambat** tercatat & notif WA terkirim | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-04** | Siswa | Scan QR lama yang sudah dipakai siswa lain, atau dari luar radius sekolah (`> 150 m`), atau lokasi mock | Ditolak dengan pesan jelas & tercatat di Log Penolakan | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-05** | Siswa | Siswa A mencoba menautkan akunnya di HP siswa B (*titip absen*) | Ditolak (409) karena siswa sudah tertaut perangkat lain | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-06** | Siswa | Scan QR kembali setelah jam pulang (`15:00`) | Jam pulang (`checkout_time`) tercatat & notif kepulangan dikirim | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-07** | Siswa / Guru | Siswa mengajukan Izin/Sakit; Guru menyetujui atau mengajukan langsung | Status izin diperbarui; siswa disetujui tidak terkena **Alpa** | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-08** | Guru | Login Guru RPL → buka Dashboard & Rekap (Harian & Bulanan) → Ekspor PDF/Excel | Hanya data siswa jurusan RPL yang muncul; file PDF/Excel terunduh | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-09** | Guru BK | Login BK → buka Rekap lintas jurusan → jalankan **Proses Alpa** → buka **Log & Audit** | Seluruh jurusan tampil; alpa dilewati pada hari libur/izin disetujui | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-10** | Admin | Kelola Data Master (Siswa/Kelas/Pengguna), Impor CSV/Excel, Reset Perangkat, Hari Libur, Backup/Restore JSON | Seluruh CRUD & Backup/Restore berjalan tanpa error | **Lulus** (`server_test.dart`) | `[ ] Diterima / [ ] Revisi` |
| **UAT-11** | Admin | Matikan node `lokal` di **Pengaturan & QR** saat sistem berjalan (*Failover*) | Sistem otomatis beralih ke `cloud1`..`cloud4` dan kembali sinkron saat pulih | **Lulus** (verifikasi API) | `[ ] Diterima / [ ] Revisi` |
| **UAT-12** | Wali Murid | Login akun Wali Murid → buka halaman **Anak Saya** | Data nama anak, kelas, dan riwayat hadir/pulang tampil | **Lulus** (fix `84a5442`) | `[ ] Diterima / [ ] Revisi` |

---

## 2. Daftar Temuan Beserta Prioritas & Bukti Perbaikan

| No | Temuan Pengujian | Prioritas | Status | Bukti Perbaikan |
|---|---|---|---|---|
| 1 | Ketidaksesuaian `bin/server.dart` pasca merge menyebabkan dropdown siswa & panel QR tidak memuat data | **Tinggi (Critical)** | **Selesai** | Commit `002a683` (`bin/server.dart` dihubungkan ke `SihadirHttpHandler`); diverifikasi lewat `smoke_test.dart` (6/6 check lulus) |
| 2 | Login sebagai `wali` memunculkan error `Bad state: No element` | **Tinggi (High)** | **Selesai** | Commit `84a5442` (penambahan menu **Anak Saya**, `_WaliPage`, dan pengaman `menuItems.isEmpty`); build web sukses |
| 3 | Uji beban 100 scan awal memakan waktu `5.690 ms` (melebihi target NFR-06 `< 3.000 ms`) | **Tinggi (High)** | **Selesai** | Commit `68fb1f6` (paralelisasi `MultiNodeStore.push()` via `Future.wait`); hasil uji ulang di `nfr_load_test.dart` turun menjadi **`2.838 ms`** |
| 4 | QR statis berisiko disebarkan ke siswa di luar area sekolah | **Sedang (Medium)** | **Selesai** | Commit `9c1f721` (rotasi QR otomatis setelah 1 siswa absen + auto-refresh QR tiap 3 detik di dashboard Admin) |
| 5 | Tidak ada tombol Logout di aplikasi siswa & Drawer dashboard tidak menutup saat logout | **Sedang (Medium)** | **Selesai** | Penambahan tombol **Keluar** di `mobile_siswa` (`resetDeviceSession()`) dan perbaikan `_logout(closeDrawer)` di `web_dashboard` |
| 6 | Kebutuhan absen masuk/pulang, rekap bulanan, hari libur, dan Backup/Restore JSON | **Rendah (Enhancement)** | **Selesai** | Commit `a7d8d52` & `6f9a754` (seluruh test case baru lulus di `server_test.dart`) |

---

## 3. Kandidat Rilis Stabil (`v1.0.0-rc1`)

Seluruh komponen berikut dinyatakan siap sebagai **Kandidat Rilis `v1.0.0-rc1`** berdasarkan verifikasi akhir:
- **`backend_server` (`v1.0.0-rc1`)**: `dart test -j 1` (**4/4 test suite lulus**, NFR-06 `2.838 ms`), `dart run tool/smoke_test.dart` (**6/6 endpoint lulus**).
- **`web_dashboard` (`v1.0.0-rc1`)**: `flutter analyze` (**0 error**), `flutter build web --no-pub` (`build/web` siap host).
- **`mobile_siswa` (`v1.0.0-rc1`)**: `flutter analyze` (**0 error**), `flutter build windows --no-pub` (`sihadir_siswa.exe` sukses), serta manifest Android (`CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `INTERNET`) siap dibuild menjadi APK rilis (`flutter build apk --release`).
- **Repositori**: `https://github.com/Bx101SXR/absensismkn7sby.git` (branch `main`).

### Catatan Berita Acara Serah Terima (Diisi saat UAT Sekolah)
- Tanggal UAT di SMKN 7 Surabaya: `_______________________`
- Perwakilan Mitra (SMKN 7 Surabaya): `_______________________`
- Ketua Tim SIHADIR: `Eka Bagus Surya`
- Dosen Pembimbing: `Nanang Fakhrur Rozi, S.ST., M.Kom.`
