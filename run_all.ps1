$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$env:NO_PROXY = "127.0.0.1,localhost"
$env:no_proxy = "127.0.0.1,localhost"

Write-Host "1. Menjalankan Backend Server (http://localhost:5000)..."
Start-Process powershell -ArgumentList "-NoExit", "-Command", "cd '$root\backend_server'; dart run bin/server.dart"

Start-Sleep -Seconds 2

Write-Host "2. Menjalankan Dashboard Web (http://localhost:8080)..."
Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$env:NO_PROXY='127.0.0.1,localhost'; cd '$root\web_dashboard'; flutter run --no-pub -d web-server --web-port 8080"
Start-Sleep -Seconds 5
Start-Process "http://localhost:8080"

Write-Host "3. Menjalankan Aplikasi Siswa (Windows)..."
Start-Process powershell -ArgumentList "-NoExit", "-Command", "`$env:NO_PROXY='127.0.0.1,localhost'; cd '$root\mobile_siswa'; flutter run --no-pub -d windows"
