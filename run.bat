@echo off
cd /d %~dp0
set SIHADIR_DEMO=1
rem WhatsApp gateway (kosongkan = simulasi, tidak benar-benar kirim)
rem set WA_GATEWAY_URL=https://wa-gateway.example.com/send
rem set WA_GATEWAY_TOKEN=token-rahasia-anda
cd backend_server
dart pub get
dart run bin\server.dart
