@echo off
setlocal enabledelayedexpansion

rem ================================================================
rem  SIHADIR — Skrip build rilis (Windows Batch)
rem  Build APK + AppBundle dengan obfuscasi + split debug info,
rem  lalu cetak SHA-256 sidik jari sertifikat signing.
rem ================================================================

rem Pakai direktori skrip sebagai working directory agar path
rem relatif (..\keys, build\release-symbols) selalu benar
rem kapan pun skrip dipanggil.
cd /d "%~dp0"

rem --- Konfigurasi (ubah sesuai kebutuhan proyek) ------------------
set "FLUTTER=flutter"
set "SYMBOLS_DIR=%CD%\build\release-symbols"
set "KEYSTORE=..\keys\release-keystore.jks"
set "KEY_ALIAS=release-key"
rem KEYSTORE_PASS boleh di-set melalui environment variable agar
rem keytool tidak meminta password interaktif, contoh:
rem     set KEYSTORE_PASS=rahasia
set "KEYTOOL_PASS="
if not "%KEYSTORE_PASS%"=="" set "KEYTOOL_PASS=-storepass %KEYSTORE_PASS%"

echo [SIHADIR] Build rilis dimulai di %CD%
echo [SIHADIR] Simbol debugging: %SYMBOLS_DIR%
echo.

rem --- Cek Flutter SDK ---------------------------------------------
where %FLUTTER%>nul 2>&1
if errorlevel 1 (
    echo [ERROR] Flutter SDK tidak ditemukan di PATH.
    echo         Pasang Flutter atau tambahkan ke PATH.
    exit /b 1
)

rem --- Buat direktori untuk simbol ---------------------------------
if not exist "%SYMBOLS_DIR%\" mkdir "%SYMBOLS_DIR%"

rem --- Reminder: keystore release ----------------------------------
if not exist "%KEYSTORE%" (
    echo [PERINGATAN] Keystore release belum ada: %KEYSTORE%
    echo              build.gradle saat ini menggunakan signingConfigs.debug,
    echo              sehingga build rilis ditandatangani dengan DEBUG keystore.
    echo              Untuk produksi, generate keystore release terlebih dahulu:
    echo.
    echo     keytool -genkey -v -keystore %KEYSTORE% -alias %KEY_ALIAS% -keyalg RSA -keysize 2048 -validity 10000
    echo.
    echo              Lalu ganti signingConfigs di android/app/build.gradle dari debug ke release.
    echo.
)

rem --- Build APK -----------------------------------------------------
echo [BUILD] flutter build apk --release --obfuscate --split-debug-info=%SYMBOLS_DIR%
call %FLUTTER% build apk --release --obfuscate --split-debug-info="%SYMBOLS_DIR%"
if errorlevel 1 (
    echo [ERROR] Build APK gagal.
    exit /b %errorlevel%
)
echo [OK] APK rilis berhasil dibangun.
echo.

rem --- Build AppBundle -----------------------------------------------
echo [BUILD] flutter build appbundle --release --obfuscate --split-debug-info=%SYMBOLS_DIR%
call %FLUTTER% build appbundle --release --obfuscate --split-debug-info="%SYMBOLS_DIR%"
if errorlevel 1 (
    echo [ERROR] Build AppBundle gagal.
    exit /b %errorlevel%
)
echo [OK] AppBundle rilis berhasil dibangun.
echo.

rem --- Sidik jari SHA-256 sertifikat signing -------------------------
echo [FINGERPRINT] SHA-256 sidik jari sertifikat signing (%KEYSTORE%)
if not exist "%KEYSTORE%" goto nogostore
where keytool>nul 2>&1
if errorlevel 1 goto nokeytool
call keytool -list -v -keystore "%KEYSTORE%" -alias "%KEY_ALIAS%" %KEYTOOL_PASS% > "%TEMP%\sihadir-cert.txt" 2>&1
findstr /i /c:"SHA-256" "%TEMP%\sihadir-cert.txt"
if errorlevel 1 goto nohash
echo [OK] Sidik jari SHA-256 tercantum di atas.
goto selesai

:nogostore
echo [PERINGATAN] Keystore %KEYSTORE% belum ada. Generate dulu, lalu jalankan ulang skrip ini.
goto selesai

:nokeytool
echo [PERINGATAN] keytool (JDK) tidak ditemukan di PATH. Sidik jari sertifikat tidak dapat dicetak.
goto selesai

:nohash
echo [CATATAN] Baris SHA-256 tidak muncul dari keytool. Periksa alias (%KEY_ALIAS%) dan password keystore.

:selesai

echo.
echo [SELESAI] Build rilis selesai.
echo       Salin nilai SHA-256 di atas ke kExpectedSignatureHash di lib/services/security_service.dart.
echo       Catatan: keytool mencetak hash huruf besar dengan titik dua (AB:CD:..),
echo       sedangkan signatureHash() native mengembalikan lowercase tanpa titik dua.
echo       Normalisasikan (lowercase + hapus titik dua) sebelum menyalin.
endlocal
exit /b 0
