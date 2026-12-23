#requires -Version 5.1
<#
.SYNOPSIS
    SIHADIR — Skrip build rilis (PowerShell).
    Build APK + AppBundle dengan obfuscasi + split debug info,
    lalu cetak SHA-256 sidik jari sertifikat signing.
#>

$ErrorActionPreference = 'Stop'

# Pakai direktori skrip sebagai working directory agar path relatif
# (..\keys, build\release-symbols) selalu benar kapan pun dipanggil.
Set-Location $PSScriptRoot

# --- Konfigurasi (ubah sesuai kebutuhan proyek) --------------------
$Flutter      = "flutter"
$SymbolsDir   = Join-Path $PSScriptRoot "build\release-symbols"
$Keystore     = Join-Path $PSScriptRoot "..\keys\release-keystore.jks"
$KeyAlias     = "release-key"
$KeystorePass = $env:KEYSTORE_PASS   # opsional; kosong = keytool meminta password interaktif

Write-Host "[SIHADIR] Build rilis dimulai di $PSScriptRoot" -ForegroundColor Cyan
Write-Host "[SIHADIR] Simbol debugging: $SymbolsDir"
Write-Host

# --- Cek Flutter SDK -----------------------------------------------
if (-not (Get-Command $Flutter -ErrorAction SilentlyContinue)) {
    Write-Error "Flutter SDK tidak ditemukan di PATH. Pasang Flutter atau tambahkan ke PATH."
    exit 1
}

# --- Buat direktori untuk simbol -----------------------------------
if (-not (Test-Path $SymbolsDir)) {
    New-Item -ItemType Directory -Path $SymbolsDir -Force | Out-Null
}

# --- Reminder: keystore release ------------------------------------
if (-not (Test-Path $Keystore)) {
    Write-Warning "Keystore release belum ada: $Keystore"
    Write-Warning "build.gradle saat ini menggunakan signingConfigs.debug, sehingga build rilis ditandatangani dengan DEBUG keystore."
    Write-Warning "Untuk produksi, generate keystore release terlebih dahulu:"
    Write-Host @"
keytool -genkey -v -keystore $Keystore -alias $KeyAlias -keyalg RSA -keysize 2048 -validity 10000
"@
    Write-Host "Lalu ganti signingConfigs di android/app/build.gradle dari debug ke release." -ForegroundColor Gray
    Write-Host
}

# --- Build APK -----------------------------------------------------
Write-Host "[BUILD] flutter build apk --release --obfuscate --split-debug-info $SymbolsDir" -ForegroundColor Cyan
& $Flutter build apk --release --obfuscate --split-debug-info $SymbolsDir
if ($LASTEXITCODE -ne 0) {
    Write-Error "Build APK gagal (exit code $LASTEXITCODE)."
    exit $LASTEXITCODE
}
Write-Host "[OK] APK rilis berhasil dibangun." -ForegroundColor Green
Write-Host

# --- Build AppBundle -----------------------------------------------
Write-Host "[BUILD] flutter build appbundle --release --obfuscate --split-debug-info $SymbolsDir" -ForegroundColor Cyan
& $Flutter build appbundle --release --obfuscate --split-debug-info $SymbolsDir
if ($LASTEXITCODE -ne 0) {
    Write-Error "Build AppBundle gagal (exit code $LASTEXITCODE)."
    exit $LASTEXITCODE
}
Write-Host "[OK] AppBundle rilis berhasil dibangun." -ForegroundColor Green
Write-Host

# --- Sidik jari SHA-256 sertifikat signing -------------------------
Write-Host "[FINGERPRINT] SHA-256 sidik jari sertifikat signing ($Keystore)" -ForegroundColor Cyan
if (-not (Test-Path $Keystore)) {
    Write-Warning "Keystore $Keystore belum ada. Generate dulu, lalu jalankan ulang skrip ini."
} elseif (-not (Get-Command keytool -ErrorAction SilentlyContinue)) {
    Write-Warning "keytool (JDK) tidak ditemukan di PATH. Sidik jari sertifikat tidak dapat dicetak."
} else {
    $keytoolArgs = @("-list", "-v", "-keystore", $Keystore, "-alias", $KeyAlias)
    if ($KeystorePass) {
        $keytoolArgs += @("-storepass", $KeystorePass)
    }
    $matches = keytool @keytoolArgs 2>&1 | Select-String -Pattern "SHA-256"
    if ($matches) {
        $matches | ForEach-Object { Write-Host "  $($_.Line)" -ForegroundColor Yellow }
        $first = ($matches | Select-Object -First 1).Line -replace '\s+', ''
        $hashOnly = $first -replace '^.*SHA-256:\s*', '' -replace ':', ''
        $normalized = $hashOnly.ToLowerInvariant()
        Write-Host "  Untuk kExpectedSignatureHash (lowercase, tanpa titik dua):" -ForegroundColor Green
        Write-Host "    $normalized" -ForegroundColor Green
    } else {
        Write-Warning "Baris SHA-256 tidak muncul dari keytool. Periksa alias ($KeyAlias) dan password keystore."
    }
}

Write-Host
Write-Host "[SELESAI] Build rilis selesai." -ForegroundColor Cyan
Write-Host "Salin nilai SHA-256 di atas ke kExpectedSignatureHash di lib/services/security_service.dart."
exit 0
