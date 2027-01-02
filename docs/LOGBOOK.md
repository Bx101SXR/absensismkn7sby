# LOG BOOK CAPSTONE PROJECT
## Rancang Bangun Aplikasi Absensi Siswa Berbasis QR Code & GPS (SIHADIR) — SMKN 7 Surabaya

**Anggota Tim:**
1. Eka Bagus Surya — NPM 06.2023.1.07709
2. Bangun Nagrianto Putra — NPM 06.2023.1.07704
3. Zidan Marvin Brillian Dhini — NPM 06.2023.1.07724
4. M. Bintang Fanisya Roni — NPM 06.2023.1.07745

**Dosen Pembimbing:** Nanang Fakhrur Rozi, S.ST., M.Kom
Program Studi Teknik Informatika — Institut Teknologi Adhi Tama Surabaya (ITATS), 2026

---

## Minggu 1 — Identifikasi Masalah & Pembentukan Tim
**Lokasi:** Surabaya, Driyorejo, Sidoarjo
**Aktivitas anggota:**
- Bangun Nagrianto Putra: mencari mitra di daerah Surabaya.
- Eka Bagus Surya: mencari mitra di daerah Driyorejo.
- Zidan Marvin Brillian Dhini: mencari mitra di daerah Sedati, Sidoarjo.
- M. Bintang Fanisya Roni: mencari mitra di daerah Driyorejo.

**Kegiatan:** Identifikasi 3 calon mitra.
**Rincian:** Mendata 3 mitra untuk diidentifikasi masalahnya, serta menyusun daftar anggota dan pembagian peran awal tim.
**Kemajuan:** 0%
**Masalah/Hambatan:** Biaya survei dan penyesuaian jadwal kunjungan dengan ketersediaan waktu mitra (ada benturan jadwal tim–mitra).
**Tgl. Pelaporan:** Rabu, 14 Oktober 2026 — **2 Jam**

---

## Minggu 2 — Observasi & Pengumpulan Data
**Lokasi:** Surabaya, Driyorejo, Sedati Sidoarjo
**Aktivitas anggota:** Seluruh anggota — wawancara mendalam dengan pihak mitra **SMKN 7 Surabaya**.

**Pertanyaan untuk mitra:**
1. Bagaimana cara absensi siswa dilakukan saat ini?
2. Apa kendala terbesar sistem absensi yang sekarang?
3. Apakah siswa diperkenankan membawa HP?
4. Notifikasi ke wali murid sebaiknya lewat WhatsApp, SMS, atau lainnya?
5. Bagaimana menangani siswa izin/sakit agar tidak terkirim notifikasi "alpa"?

**Kegiatan:** Wawancara kebutuhan ke pihak sekolah.
**Rincian:** Mengajukan 5 pertanyaan di atas untuk memahami proses absensi berjalan, kebijakan membawa HP, dan kebutuhan notifikasi WhatsApp ke wali. Hasil: fakta pendukung masalah, rumusan masalah–penyebab–dampak, serta daftar pengguna & kebutuhan awal.
**Kemajuan:** 15%
**Masalah/Hambatan:** Menyelaraskan waktu luang perwakilan sekolah untuk sesi wawancara.
**Tgl. Pelaporan:** Rabu, 21 Oktober 2026 — **3 Jam**

---

## Minggu 3 — Analisis Masalah & Aturan Dasar Absensi
**Lokasi:** ITATS
**Aktivitas anggota:**
- Eka Bagus Surya & Bangun Nagrianto: merumuskan batasan masalah (satu area sekolah, satu batas jam masuk untuk semua kelas).
- Zidan Marvin & M. Bintang Fanisya: menganalisis cara meminimalkan kecurangan titip absen.

**Kegiatan:** Analisis masalah dan penentuan aturan dasar absensi.
**Rincian:** Merancang solusi anti-titip-absen melalui kombinasi: **penautan satu perangkat untuk satu siswa** (device binding), **verifikasi QR** saat absen, dan **geofencing GPS** (radius sekolah) dengan penolakan lokasi palsu (mock location). *(Perubahan dari rencana awal "Hardware ID IP/MAC tanpa login" menjadi pendekatan QR + GPS + penautan perangkat yang lebih andal di web/HP.)*
**Kemajuan:** 35%
**Masalah/Hambatan:** Memastikan satu perangkat benar-benar terikat ke satu siswa agar tidak bisa dipindah-pindah.
**Tgl. Pelaporan:** Rabu, 28 Oktober 2026 — **3 Jam**

---

## Minggu 4 — Project Charter & Kebutuhan Awal
**Lokasi:** ITATS dan SMKN 7 Surabaya
**Aktivitas anggota:** Seluruh anggota tim SIHADIR.

**Kegiatan:** Penyusunan Project Charter dan kebutuhan awal.
**Rincian:** Menyusun Kebutuhan Fungsional (FR-01 s.d. FR-06) dan Nonfungsional (NFR) untuk **4 peran pengguna**: Siswa (absen via **login NISN + password** lalu scan QR), Guru (QR & rekap kelasnya), BK (rekap lintas jurusan), dan Admin. Termasuk WBS, jadwal/milestone, pembagian tanggung jawab, dan Risk Register awal.
**Kemajuan:** 40%
**Masalah/Hambatan:** Menyelaraskan desain keamanan (JWT HS256, hash kata sandi PBKDF2) dengan rencana sinkronisasi data multi-node.
**Tgl. Pelaporan:** Rabu, 04 November 2026 — _(isi jam)_

---

## Minggu 5 — Arsitektur Sistem & Basis Data
**Lokasi:** ITATS
**Aktivitas anggota:**
- Eka Bagus Surya & Bangun Nagrianto: merancang skema basis data lokal & cloud.
- Zidan Marvin & M. Bintang Fanisya: merancang sinkronisasi/failover basis data dan enkripsi.

**Kegiatan:** Perancangan arsitektur sistem dan struktur basis data.
**Rincian:** Merancang **basis data SQLite lokal** dengan **mirror ke Supabase (REST)** sebagai basis data cloud, memakai abstraksi **store multi-node** (slot lokal + cloud) untuk ketahanan data. Keamanan data pribadi wali murid memakai **enkripsi AES-256-GCM** (no. HP & koordinat GPS) dan **hash integritas baris (row_hash)** untuk deteksi perubahan tak sah. *(Perubahan dari rencana "PostgreSQL lokal + 4 cloud failover" menjadi SQLite lokal + Supabase; konsep multi-node tetap ada di store.)*
**Kemajuan:** 50%
**Masalah/Hambatan:** Menjaga konsistensi sinkronisasi dan integritas hash antara basis lokal dan Supabase saat koneksi terputus.
**Tgl. Pelaporan:** Rabu, 11 November 2026 — _(isi jam)_

---

## Minggu 6 — Fondasi Backend & Keamanan
**Lokasi:** ITATS
**Aktivitas anggota:** Seluruh anggota tim SIHADIR.

**Kegiatan:** Penyusunan fondasi backend sesuai output wajib Minggu 6.
**Rincian:** Merancang fondasi **REST API backend (Dart)**, skema penyimpanan **SQLite lokal + mirror Supabase**, **enkripsi AES-256-GCM** untuk data sensitif, **hash integritas (SHA-256) per baris**, serta **autentikasi JWT HS256** untuk Guru, BK, Admin, dan Wali, serta **login NISN + password** untuk Siswa (FR-01).
**Kemajuan:** 62%
**Masalah/Hambatan:** Menyelaraskan format token JWT dan hash kata sandi PBKDF2 dengan skema sinkronisasi data.
**Tgl. Pelaporan:** Rabu, 18 November 2026 — _(isi jam)_

---

## Minggu 7 — Prototipe UI & Iterasi Backend
**Lokasi:** ITATS
**Aktivitas anggota:** Seluruh anggota tim SIHADIR.

**Kegiatan:** Pembuatan prototipe antarmuka (Figma) dan iterasi fondasi backend.
**Rincian:** Merancang **diagram arsitektur sistem**, **ERD / rancangan penyimpanan**, dan **rancangan UI** (dashboard web admin/guru + aplikasi siswa). Menetapkan **keputusan teknologi**: Dart (backend REST), Flutter (web dashboard & aplikasi siswa), SQLite + Supabase (data), serta rencana notifikasi WhatsApp via gateway. Menyiapkan paket desain untuk UTS.
**Kemajuan:** 62%
**Masalah/Hambatan:** Menyusun kontrak API yang konsisten antara backend, dashboard web, dan aplikasi siswa.
**Tgl. Pelaporan:** Jumat, 20 November 2026 — _(isi jam)_

---

## Minggu 8 — Finalisasi Dokumen Perencanaan & Desain (UTS)
**Lokasi:** ITATS
**Aktivitas anggota:** Seluruh anggota tim SIHADIR.

**Kegiatan:** Finalisasi dokumen perencanaan & desain sistem (output wajib Minggu 8).
**Rincian:**
1. Revisi Proposal dan Project Charter SIHADIR.
2. Dokumen Perencanaan Proyek (WBS, jadwal, risk register).
3. Spesifikasi Kebutuhan Perangkat Lunak (SRS: FR-01 s.d. FR-06 & NFR-01 s.d. NFR-09).
4. Paket desain sistem (diagram proses, use case, activity diagram, user flow, wireframe).
5. Slide presentasi + catatan perbaikan dari dosen pembimbing.

**Kemajuan:** 63%
**Masalah/Hambatan:** Menjaga keterlacakan (traceability) antara Project Charter, PMP, dan SRS agar konsisten dengan desain.
**Tgl. Pelaporan:** Senin, 23 November 2026 — **4 Jam**

---

## Minggu 9 — Fondasi Proyek, Repositori Git & Skema DB Awal
**Lokasi:** ITATS
**Aktivitas anggota:**
- Eka Bagus Surya & Bangun Nagrianto: menyiapkan repositori GitHub, struktur proyek client-server, dan skema DB awal.
- Zidan Marvin & M. Bintang Fanisya: membangun fondasi server REST API (Dart) & proyek Flutter awal.

**Kegiatan:** Fondasi proyek, repositori Git, dan skema DB awal (output wajib Minggu 9).
**Rincian:**
1. Repositori Git publik untuk penilaian: **https://github.com/Bx101SXR/absensismkn7sby**.
2. Struktur proyek: `backend_server`, `mobile_siswa`, `web_dashboard` + instruksi menjalankan aplikasi.
3. Skema **SQLite lokal + mirror Supabase**, dengan enkripsi AES-256-GCM dan hash integritas baris.
4. Menjalankan fondasi backend REST API dan antarmuka awal Flutter.
5. Bukti implementasi awal & riwayat kontribusi di GitHub.
**Kemajuan:** 64%
**Masalah/Hambatan:** Penyesuaian sertifikat TLS dan proxy jaringan lokal saat mengunduh paket & akses GitHub.
**Tgl. Pelaporan:** Rabu, 25 November 2026 — **5 Jam**

---

## Minggu 10 — Fitur Inti & Integrasi API
**Lokasi:** ITATS
**Aktivitas anggota:** Seluruh anggota tim SIHADIR.

**Kegiatan:** Pengembangan fitur inti dan integrasi API (output wajib Minggu 10).
**Rincian:**
1. Fitur inti yang dapat didemonstrasikan: **Login (NISN+password untuk siswa, JWT untuk admin/guru/BK/wali)**, Data Master, **Absensi QR per kelas + GPS geofencing + penautan perangkat**, Rekap & ekspor PDF/Excel, Izin/Sakit, dan **Notifikasi WhatsApp**.
2. Integrasi antarmodul: `mobile_siswa` & `web_dashboard` terhubung ke `backend_server` (REST) serta sinkronisasi Supabase.
3. Bukti commit & kontribusi anggota di GitHub.
4. Daftar fitur selesai (FR-01 s.d. FR-06) & fitur lanjutan (rotasi QR, rekap bulanan, hari libur, impor siswa, backup/restore).
5. Catatan kendala & rencana perbaikan UI login, viewfinder kamera QR, dan panel admin.
**Kemajuan:** 66%
**Masalah/Hambatan:** Tampilan login, kamera scan QR di desktop, dan panel admin perlu dirapikan; penambahan tombol logout siswa.
**Tgl. Pelaporan:** Rabu, 02 Desember 2026 — **6 Jam**

---

## Minggu 11 — Integrasi Penuh, Pengujian & Perbaikan Bug
**Lokasi:** ITATS dan SMKN 7 Surabaya
**Aktivitas anggota:** Seluruh anggota tim SIHADIR.

**Kegiatan:** Integrasi penuh, pengujian fungsional/NFR, dan perbaikan bug (output wajib Minggu 11).
**Rincian:**
1. Versi aplikasi terintegrasi: absen masuk/pulang, **QR per kelas (anti-bentrok antar guru)**, rekap harian & bulanan, manajemen hari libur/kerja, halaman "Anak Saya" untuk Wali, serta Backup/Restore.
2. Test case & hasil pengujian (`server_test.dart`: skenario REST API, rotasi QR, masuk/pulang, hari libur, rekap, integritas hash/tamper — lulus).
3. Daftar bug/temuan (entrypoint `server.dart` pasca-merge, login wali, dropdown kelas tertaut device, auto-refresh QR).
4. Perbaikan & pengujian ulang (`dart analyze` 0 error, `dart test` lulus, build web & Windows berhasil).
5. Pembaruan status kebutuhan/backlog (FR-01 s.d. FR-06 & NFR-01 s.d. NFR-09 selesai).
**Kemajuan:** 68%
**Masalah/Hambatan:** Sinkronisasi entrypoint backend dan penautan halaman khusus Wali Murid.
**Tgl. Pelaporan:** Rabu, 09 Desember 2026 — **6 Jam**

---

## Minggu 12 — Deployment, Konfigurasi & Smoke Test
**Lokasi:** ITATS / Server Deployment
**Aktivitas anggota:** Seluruh anggota tim SIHADIR.

**Kegiatan:** Deployment aplikasi, konfigurasi lingkungan, dan smoke test (output wajib Minggu 12).
**Rincian:**
1. **Deployment ke VPS Ubuntu Server 24.04 memakai Docker.** Backend diekspos sebagai **URL HTTPS permanen via Tailscale Funnel**; **dashboard Flutter Web di-hosting di Cloudflare**; **gateway WhatsApp OpenWA (WAHA)** berjalan di container Docker yang sama (jaringan `sihadirnet`); **Supabase** sebagai basis data cloud. Aplikasi siswa didistribusikan sebagai **APK Android**.
2. URL/bukti akses aplikasi beserta kredensial uji.
3. Dokumentasi konfigurasi (OpenWA, Supabase, env) dan langkah deployment (build image, run container, auto-restart).
4. Smoke test pada lingkungan deployment (endpoint `/api/config` & alur login/absen).
5. Catatan kendala deployment (VPS NAT tanpa port inbound, stabilitas koneksi) + penanganan (Tailscale Funnel + watchdog).
**Kemajuan:** 69%
**Masalah/Hambatan:** VPS NAT memblokir port inbound langsung; diatasi dengan Tailscale Funnel dan skrip watchdog agar layanan tetap hidup.
**Tgl. Pelaporan:** Rabu, 16 Desember 2026 — **4 Jam**

---

## Minggu 13 — UAT & Kandidat Rilis
**Lokasi:** SMKN 7 Surabaya
**Aktivitas anggota:** Seluruh anggota tim SIHADIR & Mitra SMKN 7 Surabaya.

**Kegiatan:** User Acceptance Test (UAT) dan finalisasi kandidat rilis (output wajib Minggu 13).
**Rincian:**
1. Skenario & hasil UAT bersama guru, BK, admin, dan siswa SMKN 7 Surabaya (login siswa, absen QR per kelas, rekap, notifikasi WA ke wali).
2. Daftar temuan UAT beserta prioritasnya.
3. Bukti perbaikan temuan utama (mis. penyederhanaan form gateway WA ke OpenWA, QR per kelas agar beberapa guru tak bentrok, auto-hapus log/audit harian).
4. Kandidat rilis / versi aplikasi stabil untuk serah terima.
5. Panduan penggunaan awal (siswa, guru, admin).
**Kemajuan:** 70%
**Masalah/Hambatan:** Menyesuaikan jadwal UAT dengan pihak sekolah.
**Tgl. Pelaporan:** Rabu, 23 Desember 2026 — **4 Jam**

---

## LEMBAR PENGESAHAN LOG BOOK
**Judul:** Rancang Bangun Aplikasi Absensi Siswa Berbasis QR Code dan Teknologi GPS (SIHADIR) untuk SMKN 7 Surabaya
**Tahun Pelaksanaan:** 2026

Telah disetujui oleh Dosen Pembimbing pada {hari}, {tanggal lengkap}.

Penyusun,
- Eka Bagus Surya — NPM 06.2023.1.07709 — ________________
- Bangun Nagrianto Putra — NPM 06.2023.1.07704 — ________________
- Zidan Marvin Brillian Dhini — NPM 06.2023.1.07724 — ________________
- M. Bintang Fanisya Roni — NPM 06.2023.1.07745 — ________________
