$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$env:NO_PROXY = "127.0.0.1,localhost"
$env:no_proxy = "127.0.0.1,localhost"

# ------------------------------------------------------------
# 0. OpenWA WhatsApp Gateway (http://localhost:2785)
# ------------------------------------------------------------
Write-Host "0. Menyiapkan OpenWA WhatsApp Gateway..." -ForegroundColor Cyan
$openwaDir = Join-Path $root "openwa_gateway"

# Install dependensi jika belum ada
if (-not (Test-Path (Join-Path $openwaDir "node_modules"))) {
    Write-Host "   - npm install (OpenWA, pertama kali, boleh lama)..." -ForegroundColor Cyan
    Start-Process powershell -ArgumentList "-NoExit", "-Command", "cd '$openwaDir'; npm install" -Wait
}

# Build OpenWA
Write-Host "   - npm run build (OpenWA)..." -ForegroundColor Cyan
Start-Process powershell -ArgumentList "-NoExit", "-Command", "cd '$openwaDir'; npm run build" -Wait

# Jalankan OpenWA gateway di background
Write-Host "   - Menyalakan OpenWA di http://localhost:2785 ..." -ForegroundColor Cyan
Start-Process powershell -ArgumentList "-NoExit", "-Command", "cd '$openwaDir'; npm run start:prod"

# Tunggu gateway siap
Start-Sleep -Seconds 8

# ------------------------------------------------------------
# 1. Backend Server SIHADIR (http://localhost:5000)
# ------------------------------------------------------------
Write-Host "1. Menjalankan Backend Server (http://localhost:5000)..." -ForegroundColor Cyan
Start-Process powershell -ArgumentList "-NoExit", "-Command", "cd '$root\backend_server'; dart run bin/server.dart"

Start-Sleep -Seconds 2

# ------------------------------------------------------------
# 2. Dashboard Web (http://localhost:8080)
# ------------------------------------------------------------
Write-Host "2. Menjalankan Dashboard Web (http://localhost:8080)..." -ForegroundColor Cyan
Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$env:NO_PROXY='127.0.0.1,localhost'; cd '$root\web_dashboard'; flutter run --no-pub -d web-server --web-port 8080"
Start-Sleep -Seconds 5
Start-Process "http://localhost:8080"

# ------------------------------------------------------------
# 3. Aplikasi Siswa (Windows)
# ------------------------------------------------------------
Write-Host "3. Menjalankan Aplikasi Siswa (Windows)..." -ForegroundColor Cyan
Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$env:NO_PROXY='127.0.0.1,localhost'; cd '$root\mobile_siswa'; flutter run --no-pub -d windows"

Write-Host "`nSemua komponen SIHADIR + OpenWA gateway sedang berjalan." -ForegroundColor Green
Write-Host "OpenWA Gateway : http://localhost:2785" -ForegroundColor Green
Write-Host "Backend SIHADIR: http://localhost:5000" -ForegroundColor Green
Write-Host "Dashboard      : http://localhost:8080" -ForegroundColor Green
