# Paket Desain Sistem — SIHADIR (SMKN 7 Surabaya)

Dokumen ini merupakan bagian dari **Output Wajib Minggu 8** (*Paket Desain Sistem*) untuk aplikasi **SIHADIR (Sistem Monitoring Absensi Siswa Berbasis QR Code dan Teknologi GPS)**.

---

## 1. Diagram Proses (Model Sistem SIHADIR)

```mermaid
flowchart LR
    subgraph Client["Klien (Mobile & Web)"]
        S["Aplikasi Siswa (Flutter Android)<br/>Tanpa Login · Hardware ID"]
        W["Dashboard Web (Flutter Web)<br/>Guru · BK · Admin · Wali Murid"]
    end

    subgraph Server["Backend REST API (Dart)"]
        API["SihadirHttpHandler<br/>JWT HS256 · Rate Limit"]
        SVC["SihadirService<br/>Validasi QR, GPS, Cutoff, Libur"]
        SEC["CryptoUtils<br/>AES-256-GCM · SHA-256 · PBKDF2"]
    end

    subgraph Data["Penyimpanan Multi-Node & Eksternal"]
        DB1["Node Lokal (SQLite)"]
        DBC["Node Cloud 1..4 (Failover)"]
        SB["Supabase REST API"]
        WA["WhatsApp Gateway<br/>(Generik / Baileys / OpenWA / Convia)"]
    end

    S -->|"HTTP/HTTPS JSON"| API
    W -->|"HTTP/HTTPS JSON + JWT"| API
    API --> SVC
    SVC --> SEC
    SVC --> DB1
    DB1 -->|"Push + SHA-256"| DBC
    SVC <-->|"Push / Pull"| SB
    SVC -->|"Notifikasi Hadir/Terlambat/Pulang/Alpa"| WA
```

---

## 2. Use Case Diagram & Pembatasan Hak Akses

```mermaid
flowchart LR
    Siswa((Siswa))
    Guru((Guru))
    BK((Guru BK))
    Admin((Admin))
    Wali((Wali Murid))

    UC1["Tautkan Hardware ID (Scan Pertama)"]
    UC2["Scan QR & Validasi GPS (Masuk/Pulang)"]
    UC3["Ajukan Izin / Sakit & Lihat Riwayat"]
    UC4["Login JWT & Reset Kata Sandi WA"]
    UC5["Lihat Rekap Per Jurusan & Ekspor PDF/Excel"]
    UC6["Setujui / Tolak Izin & Sakit"]
    UC7["Lihat Rekap Lintas Jurusan & Log Audit"]
    UC8["Proses Alpa Harian"]
    UC9["Kelola Data Master, Reset Perangkat, Impor"]
    UC10["Pengaturan Area GPS, Jam, Libur, QR, Failover, Backup"]
    UC11["Lihat Kehadiran Anak Saya"]

    Siswa --> UC1
    Siswa --> UC2
    Siswa --> UC3

    Guru --> UC4
    Guru --> UC5
    Guru --> UC6

    BK --> UC4
    BK --> UC7
    BK --> UC8

    Admin --> UC4
    Admin --> UC7
    Admin --> UC8
    Admin --> UC9
    Admin --> UC10

    Wali --> UC4
    Wali --> UC11
```

---

## 3. Activity Diagram — Validasi Absensi Siswa (FR-03 & Rotasi QR)

```mermaid
flowchart TD
    A([Siswa Buka Aplikasi]) --> B{Hardware ID Terdaftar?}
    B -- Tidak --> C["Pilih Kelas & Nama Siswa"]
    C --> D["Simpan Hardware ID di Perangkat & Server"]
    D --> E["Ketuk Scan QR & Absen"]
    B -- Ya --> E
    E --> F["Scan QR Code & Ambil Koordinat GPS"]
    F --> G{"QR Token Valid &<br/>Belum Kedaluwarsa?"}
    G -- Tidak --> R1["Tolak + Catat Log Penolakan"]
    G -- Ya --> H{"GPS Asli (Bukan Mock)<br/>& Akurasi <= 200 m?"}
    H -- Tidak --> R1
    H -- Ya --> I{"Jarak Haversine<br/><= Radius Sekolah?"}
    I -- Tidak --> R1
    I -- Ya --> J{"Hari Kerja &<br/>Bukan Hari Libur?"}
    J -- Tidak --> R1
    J -- Ya --> K{"Sudah Absen Masuk<br/>Hari Ini?"}
    K -- Belum --> L{"Jam <= Batas Masuk?"}
    L -- Ya --> M["Simpan Status: Hadir"]
    L -- Tidak --> N["Simpan Status: Terlambat"]
    K -- Sudah --> O{"Sudah Jam Pulang &<br/>Belum Pulang?"}
    O -- Ya --> P["Simpan Jam Pulang"]
    O -- Tidak --> Q["Info: Sudah Tercatat / Lengkap"]
    M --> S["Kirim Notifikasi WA + Putar QR Baru"]
    N --> S
    P --> S
    S --> Z([Tampilkan Konfirmasi])
    R1 --> Z
```

---

## 4. User Flow Per Peran

1. **Siswa (`mobile_siswa`) — Maksimal 3 Ketukan (NFR-07)**:
   - *Scan Pertama*: Buka Aplikasi → Pilih Kelas & Nama → **Ini Saya** → Beranda Siswa.
   - *Absen Harian*: Buka Aplikasi (1) → Ketuk **Scan QR & Absen** (2) → Arahkan Kamera ke QR (3) → Konfirmasi Hadir / Terlambat / Pulang.
2. **Guru (`web_dashboard`)**:
   - Login → Dashboard & Rekap (terfilter otomatis sesuai jurusan guru) → Filter Tanggal/Kelas/Bulanan → Ekspor PDF/Excel → Menu **Izin & Sakit** (Setujui/Tolak).
3. **Guru BK (`web_dashboard`)**:
   - Login → Dashboard & Rekap (semua jurusan) → **Proses Alpa** (lewatkan siswa izin disetujui & hari libur) → **Log & Audit** (Penolakan & Notifikasi WA).
4. **Admin (`web_dashboard`)**:
   - Login → **Data Master** (Siswa, Kelas, Pengguna, Reset Perangkat, Impor CSV/Excel) → **Pengaturan & QR** (Koordinat, Radius, Jam Masuk/Pulang, Hari Kerja, Hari Libur, WA Gateway, Supabase Push/Pull, Multi-Node Failover, Backup/Restore JSON).
5. **Wali Murid (`web_dashboard` & WhatsApp)**:
   - Menerima pesan WhatsApp otomatis saat anak Hadir, Terlambat, Pulang, atau Alpa; serta dapat login ke halaman **Anak Saya** untuk melihat riwayat kehadiran.

---

## 5. Matriks Keterlacakan Kebutuhan (Traceability Matrix)

| ID | Kebutuhan | Implementasi Kode | Pengujian |
|---|---|---|---|
| **FR-01** | Autentikasi, JWT, Reset Kata Sandi WA, Lockout | `sihadir_service.dart` (`login`, `resetRequest`, `resetConfirm`), `crypto_utils.dart` | `sihadir_test.dart`, `server_test.dart` |
| **FR-02** | Data Master, 1 Area Sekolah, 1 Jam Masuk/Pulang, Hari Libur | `sihadir_service.dart` (`addEntity`, `editEntity`, `addHoliday`), `web_dashboard` | `srs_acceptance_test.dart`, `server_test.dart` |
| **FR-03** | Absen QR + GPS tanpa login, Hardware ID, Rotasi QR 1x pakai | `sihadir_service.dart` (`registerDevice`, `submitAbsen`), `mobile_siswa` | `server_test.dart` (UT-01..UT-07 & Rotasi QR) |
| **FR-04** | Rekap Harian & Bulanan per Jurusan/Lintas Jurusan, Ekspor PDF/Excel | `sihadir_service.dart` (`buildRekap`, `buildMonthlyRekap`, `exportRekapPdf/Excel`) | `server_test.dart` (UT-08, UT-09) |
| **FR-05** | Notifikasi WhatsApp (Generik, Baileys, OpenWA, Convia) | `sihadir_service.dart` (`_sendWa`, `_notifyStudent`) | `srs_acceptance_test.dart` |
| **FR-06** | Izin/Sakit (Siswa & Staf) dan Proses Alpa | `sihadir_service.dart` (`submitLeave`, `decideLeave`, `prosesAlpa`) | `server_test.dart` (UT-10, UT-11) |
| **NFR-01..03** | AES-256-GCM, SHA-256, Multi-Node Failover & Supabase | `crypto_utils.dart`, `multi_node_store.dart`, `supabase_client.dart` | `sihadir_test.dart` (UT-12, UT-13) |
| **NFR-05, 09** | Kontrol Akses Peran & Audit Log Penolakan/WA | `server_handler.dart` (`_requireAuth`), `sihadir_service.dart` (`getLogs`) | `server_test.dart` (UT-14) |

---

## 6. Wireframe Low-Fidelity

### A. Aplikasi Mobile Siswa (`mobile_siswa`)
```text
+-----------------------------------+
| SIHADIR · SMKN 7 Surabaya    [↻][⎋]|
| Ahmad Fauzi · X RPL 1             |
+-----------------------------------+
| Jam Masuk: 07:00 | Radius: 150 m  |
+-----------------------------------+
| Hari Ini: Hadir (06:50:12)        |
| Bulan Ini: Hadir 12 · Telat 1     |
+-----------------------------------+
| +-------------------------------+ |
| |        [ 📷 QR ICON ]         | |
| |      Scan QR & Absen          | |
| +-------------------------------+ |
| [ Izin / Sakit ]   [ Riwayat ]    |
+-----------------------------------+
```

### B. Dashboard Web Staf & Admin (`web_dashboard`)
```text
+------------------+--------------------------------------------+
| SIHADIR          | Dashboard & Rekap        [Admin] [Keluar]  |
| SMKN 7 Surabaya  +--------------------------------------------+
| ---------------- | [Hadir] [Telat] [Izin/Sakit] [Alpa] [Belum]|
| > Rekap          +--------------------------------------------+
|   Izin & Sakit   | (Harian|Bulanan) [Tanggal] [Kelas] [PDF/XL]|
|   Data Master    +--------------------------------------------+
|   Pengaturan &QR | NIS | Nama | Kelas | Status | Masuk |Pulang|
|   Log & Audit    | ------------------------------------------ |
| ---------------- | 24001 | Ahmad | X RPL 1 | Hadir | 06:50|-  |
| [Admin]     [⎋]  |                                            |
+------------------+--------------------------------------------+
```
