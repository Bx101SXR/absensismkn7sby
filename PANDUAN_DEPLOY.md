# Panduan Deploy & Anti-Sleep — SIHADIR

Dokumen ini menjelaskan kenapa app sering "Down 503" dan cara membuatnya andal.

---

## 1. Kenapa app sering Down (503)?

App di-hosting di **blitz.cloud paket Free**. Paket Free **menidurkan app setelah ~30 menit tanpa kunjungan** (status "Asleep"). App yang tidur mengembalikan **HTTP 503** sampai dibangunkan → itulah yang dideteksi UptimeRobot sebagai "Down".

> Ini **bukan bug kode**. Build/deploy terakhir sukses. Ini batasan paket Free.

**Penting:** Render paket Free **juga tidur** (spin-down ~15 menit). Jadi "gratis + tidak pernah tidur" praktis tidak ada untuk stack ini (Dart + SQLite).

---

## 2. Risiko yang LEBIH penting dari sekadar tidur: data bisa hilang

Backend menyimpan database di file lokal (`/app/data`). Di host container (blitz, Render, dll.), storage ini **sementara (ephemeral)** — **bisa hilang saat container restart atau redeploy.**

**Solusi (gratis):** aktifkan **Supabase** sebagai sumber data permanen.
Kode sudah mendukung ini — setiap tulisan otomatis disinkron ke Supabase, dan ada fungsi restore (`pullFromSupabase`). Dengan Supabase aktif, data absensi aman walau container tidur/restart.

### Cara aktifkan Supabase (gratis)
1. Buat project gratis di https://supabase.com → Project Settings → API.
2. Salin **Project URL** dan **anon/service key**.
3. Set sebagai environment variable app (di blitz: Settings → Env; di Render: Environment):
   - `SUPABASE_URL` = URL project
   - `SUPABASE_KEY` = key
4. Restart app. Data kini bertahan permanen di Supabase.

---

## 3. Opsi agar app tidak tidur (pilih salah satu)

| Opsi | Biaya | Andal? | Catatan |
|---|---|---|---|
| **A. blitz "Keep it awake"** (sudah ada di dashboard) | ~3 EUR/bln **per app** | ✅ Nyala 24 jam | Paling cepat; Anda sudah di blitz. Ada promo XMAS26. **Dua app** (backend + OpenWA) harus di-keep-awake. |
| **B. Render Starter** | ~7 USD/bln | ✅ Nyala 24 jam | Bisa pasang disk permanen; tetap sebaiknya pakai Supabase. |
| **C. Free + keep-alive ping** | Gratis | ⚠️ Sebagian | Hanya berfungsi di host yang "bangun saat diakses" (mis. Render Free). Request pertama lambat (cold start). Di blitz Free, ping monitor tampaknya tidak membangunkan. |
| **D. VPS kecil** (mis. 1 USD–5 USD/bln) | Murah | ✅ Nyala 24 jam | Kendali penuh, tapi perlu kelola server sendiri. |

**Rekomendasi:** untuk sistem absensi sekolah yang harus siap saat jam masuk, pilih **A** atau **B** (nyala 24 jam) **+ Supabase** (data permanen). Keandalan kecil berbayar jauh lebih murah daripada data absensi hilang.

---

## 4. Deploy ke Render (opsi B) — langkah singkat

Repo sudah punya `render.yaml` dan `backend_server/Dockerfile`.

1. Push kode ke GitHub (sudah).
2. Di https://render.com → **New → Blueprint** → hubungkan repo ini. Render membaca `render.yaml`.
3. Isi environment variable yang `sync: false`:
   - `ADMIN_PASSWORD` — sandi admin awal (WAJIB; jangan kosong).
   - `SUPABASE_URL`, `SUPABASE_KEY` — agar data permanen.
   - `WA_PROVIDER`, `WA_GATEWAY_URL`, `WA_GATEWAY_TOKEN` — untuk notifikasi WhatsApp (jika dipakai).
   - **JANGAN** set `SIHADIR_DEMO` (biarkan kosong = mode produksi).
4. Pilih plan **Starter** (bukan Free) agar tidak tidur.
5. Deploy. Cek `https://<app>.onrender.com/health` → harus `200`.

> `AES_KEY` & `JWT_KEY` dibuat otomatis oleh Render (`generateValue: true`).

---

## 5. Keep-alive (opsi C, hanya jika tetap pakai Free di host yang wake-on-request)

Buat cron ping tiap ~10 menit (mis. via cron-job.org gratis) ke `/health`. Ini mencegah spin-down di Render Free, tetapi **tidak menjamin** di semua host dan tetap ada cold-start. Bukan pengganti paket berbayar untuk keandalan penuh.

---

## 6. Checklist keamanan saat go-live (dari audit)

- [ ] `SIHADIR_DEMO` **tidak** di-set di produksi.
- [ ] `ADMIN_PASSWORD` di-set; ganti semua sandi default lama (`admin123`, `guru123`, dll.) di DB produksi.
- [ ] `SUPABASE_URL`/`SUPABASE_KEY` di-set (data permanen).
- [ ] Masih ada temuan **H1** (bypass GPS) dan M/L di laporan audit — perlu ditindaklanjuti.
