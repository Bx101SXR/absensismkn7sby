# Slide Presentasi & Catatan Perbaikan Dosen — SIHADIR (Minggu 8)

Dokumen ini berisi kerangka **Slide Presentasi** (*Output Wajib Minggu 8*) beserta **Catatan Perbaikan dari Dosen Pembimbing** untuk proyek **SIHADIR (SMKN 7 Surabaya)**.

---

## A. Kerangka Slide Presentasi (10 Slide)

1. **Slide 1 — Judul & Tim**:
   - *Rancang Bangun Aplikasi Absensi Siswa Berbasis QR Code dan Teknologi GPS (SIHADIR) untuk SMKN 7 Surabaya*.
   - Anggota Tim (4 Mahasiswa Teknik Informatika ITATS) & Dosen Pembimbing.
2. **Slide 2 — Latar Belakang & Rumusan Masalah**:
   - Hasil wawancara SMKN 7 Surabaya: titip absen, manipulasi lokasi/perangkat, komunikasi wali murid (WhatsApp), rekap terpisah Guru vs BK, dan pengelolaan izin/sakit.
3. **Slide 3 — Tujuan & Indikator Keberhasilan**:
   - Absensi siswa tanpa login via Hardware ID, geofencing GPS, notifikasi WhatsApp otomatis, enkripsi AES-256 + integritas SHA-256 + failover.
4. **Slide 4 — Ruang Lingkup & Batasan Sistem**:
   - 1 area sekolah (radius GPS), 1 batas jam masuk/pulang, pembatasan akses Guru (per jurusan) vs BK (lintas jurusan).
5. **Slide 5 — Kebutuhan Fungsional (FR-01 s.d. FR-06)**:
   - Ringkasan prioritas MoSCoW (Must: FR-01, FR-02, FR-03; Should: FR-04, FR-05; Could: FR-06).
6. **Slide 6 — Kebutuhan Nonfungsional (NFR-01 s.d. NFR-09)**:
   - Keamanan (AES-256, PBKDF2/bcrypt, JWT), Integritas (SHA-256), Ketersediaan (Failover), Kinerja (< 3 dtk, 100 user), Kegunaan (<= 3 ketukan).
7. **Slide 7 — Arsitektur Sistem & Basis Data**:
   - Client–Server (`mobile_siswa` Android + `web_dashboard` Chrome/Edge + `backend_server` Dart REST API + Multi-Node & Supabase).
8. **Slide 8 — Diagram Proses, Use Case, & Activity Diagram**:
   - Alur validasi berurutan: Hardware ID → QR Token (rotasi 1x pakai) → Anti-Mock GPS → Radius Haversine → Hari Libur/Kerja → Masuk/Pulang.
9. **Slide 9 — Wireframe Low-Fidelity (Mobile & Web)**:
   - Tampilan beranda siswa (<= 3 ketukan) dan dashboard sidebar Admin/Guru/BK.
10. **Slide 10 — Rencana Iterasi & Pengujian (UT-01 s.d. UT-14)**:
    - Jadwal WBS hingga UAT bersama SMKN 7 Surabaya.

---

## B. Catatan Perbaikan dari Dosen Pembimbing

| No | Bagian / Dokumen | Catatan Masukan / Perbaikan | Status Tindak Lanjut |
|---|---|---|---|
| 1 | Hak Akses Rekap (FR-04) | Pisahkan tampilan rekap: Guru hanya melihat jurusannya sendiri, sedangkan Guru BK melihat seluruh jurusan. | **Selesai** (diterapkan di `scopeStudents` & `buildRekap`) |
| 2 | Identitas Perangkat (FR-03) | MAC Address & IP tidak stabil di HP Android modern; gunakan identifier acak stabil yang disimpan di aplikasi dan dapat direset Admin. | **Selesai** (`sihadir_dev` UUID + fitur Reset Perangkat di Data Master) |
| 3 | Mekanisme Izin/Sakit (FR-06) | Perjelas alur agar siswa maupun guru dapat mengajukan izin/sakit, dan siswa yang disetujui tidak mendapat notifikasi Alpa. | **Selesai** (`submitLeave`, `submitLeaveByStaff`, & filter `prosesAlpa`) |
| 4 | Keamanan QR Code | Cegah penyalahgunaan QR dari luar area sekolah dengan rotasi QR setelah dipakai siswa. | **Selesai** (rotasi QR otomatis setiap 1 siswa berhasil absen + auto-refresh dashboard) |
| 5 | Keterlacakan Dokumen | Pastikan seluruh FR-01 s.d. FR-06 dan NFR terhubung ke skenario uji UT-01 s.d. UT-14. | **Selesai** (terdokumentasi di `docs/paket_desain_sistem.md`) |
