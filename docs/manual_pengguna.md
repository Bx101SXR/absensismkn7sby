# Manual Pengguna (User Guide) — SIHADIR

Panduan singkat penggunaan aplikasi **SIHADIR** untuk masing-masing peran di **SMKN 7 Surabaya**.

---

## 1. Siswa (`mobile_siswa` — Aplikasi Mobile Android)
1. **Pendaftaran Perangkat (Pertama Kali Saja)**:
   - Buka aplikasi **SIHADIR Siswa**.
   - Pilih **Kelas** lalu pilih **Nama Siswa** Anda.
   - Tekan **Ini Saya — Tautkan Perangkat**. Setelah tertaut, Anda tidak perlu login akun lagi.
2. **Absen Masuk & Pulang**:
   - Buka aplikasi → tekan **Scan QR & Absen**.
   - Arahkan kamera ke **QR Code Sekolah** (pastikan GPS aktif dan Anda berada di area sekolah).
   - Setelah konfirmasi **Hadir** atau **Terlambat** muncul, QR akan otomatis berganti untuk siswa berikutnya.
   - Untuk **Absen Pulang**, lakukan scan QR kembali setelah jam pulang yang ditentukan Admin.
3. **Ajukan Izin / Sakit & Lihat Riwayat**:
   - Tekan **Izin / Sakit** → pilih jenis (`Izin` atau `Sakit`), tanggal, dan alasan → tekan **Kirim**.
   - Tekan **Riwayat** untuk melihat catatan jam masuk, jam pulang, dan status harian.

---

## 2. Guru (`web_dashboard` — Chrome / Edge)
1. Buka halaman **Web Dashboard** → login menggunakan akun Guru (mis. `guru_rpl`).
2. Menu **Dashboard & Rekap**:
   - Pantau kartu ringkasan dan tabel kehadiran siswa **khusus jurusan Anda** (mode **Harian** atau **Bulanan**).
   - Gunakan tombol **PDF** atau **Excel** untuk mengunduh laporan kehadiran.
3. Menu **Izin & Sakit**:
   - Klik **Setujui** atau **Tolak** pada pengajuan siswa yang masuk.

---

## 3. Guru BK (`web_dashboard` — Chrome / Edge)
1. Login menggunakan akun BK (`bk`).
2. Menu **Dashboard & Rekap**:
   - Lihat rekap kehadiran **lintas seluruh jurusan** dan filter berdasarkan kelas, jurusan, atau siswa terlambat.
   - Klik **Proses Alpa** di akhir jam masuk untuk menandai siswa yang belum absen dan tidak memiliki izin disetujui (otomatis melewati hari libur).
3. Menu **Log & Audit**:
   - Pantau riwayat percobaan absen yang ditolak dan status pengiriman notifikasi WhatsApp ke wali murid.

---

## 4. Admin (`web_dashboard` — Chrome / Edge)
1. Login menggunakan akun Admin (`admin`).
2. Menu **Data Master**:
   - Kelola **Data Siswa**, **Data Kelas**, dan **Pengguna & Peran** (termasuk menautkan akun Wali Murid ke siswa).
   - Gunakan **Impor CSV/Excel** untuk memasukkan daftar siswa secara massal, atau **Reset Perangkat** jika ada siswa yang berganti HP.
3. Menu **Pengaturan & QR**:
   - Atur koordinat **Latitude/Longitude sekolah**, **Radius (m)**, **Jam Masuk**, **Jam Pulang**, dan **Hari Kerja**.
   - Tampilkan **QR Code Absensi Sekolah** di layar (otomatis refresh tiap 3 detik saat dipakai siswa) atau klik **Buat Ulang QR** kapan saja.
   - Kelola **Hari Libur**, konfigurasi **WhatsApp Gateway** & **Supabase**, pantau status failover **Database Multi-Node**, serta lakukan **Backup / Restore JSON**.

---

## 5. Wali Murid (`web_dashboard` & WhatsApp)
1. **Notifikasi WhatsApp**: menerima pesan otomatis saat anak tercatat **Hadir**, **Terlambat**, **Pulang**, atau **Alpa**.
2. **Web Dashboard**: login dengan akun Wali (`wali`) untuk membuka halaman **Anak Saya** dan melihat riwayat kehadiran harian anak.
