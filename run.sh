#!/bin/sh
cd "$(dirname "$0")"
SIHADIR_DEMO=${SIHADIR_DEMO:-1}
# WhatsApp gateway (kosongkan = simulasi, tidak benar-benar kirim)
# WA_GATEWAY_URL=https://wa-gateway.example.com/send
# WA_GATEWAY_TOKEN=token-rahasia-anda
export SIHADIR_DEMO WA_GATEWAY_URL WA_GATEWAY_TOKEN
cd backend_server
dart pub get
dart run bin/server.dart
