# SIHADIR Mobile - Flutter App

Multi-platform attendance app (Android, iOS, Web, Windows, macOS, Linux) for the SIHADIR absensi system.

## Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.0.0+)
- Dart backend running from `backend_server/bin/server.dart`

## Setup

### 1. Configure backend URL

Edit `lib/services/api_service.dart` and change `baseUrl` to your backend:

```dart
static const String baseUrl = 'http://10.0.2.2:5000'; // Android emulator
// static const String baseUrl = 'http://192.168.1.100:5000'; // Physical device
// static const String baseUrl = 'http://localhost:5000'; // Web / same machine
```

### 2. Install dependencies

```bash
cd sihadir/flutter_app
flutter pub get
```

### 3. Run

```bash
# Android
flutter run -d android

# iOS
flutter run -d ios

# Web
flutter run -d chrome

# Windows
flutter run -d windows

# macOS
flutter run -d macos

# Linux
flutter run -d linux
```

## Features

| Feature | Role | Description |
|---------|------|-------------|
| Login | guru, admin, wali | Authenticate with JWT |
| Absen GPS | All students | Submit attendance with location validation |
| Device registration | All students | Register device ID to student record |
| School config | All | View school name, radius, cutoff time |
| Home dashboard | All | Role-based dashboard |

## Backend API Integration

The app calls these endpoints on the Dart backend:

- `POST /api/login` - Authentication
- `GET /api/me` - Current user
- `POST /api/absen` - Submit attendance (device_id, qr, lat, lng, accuracy)
- `GET /api/config` - School configuration
- `GET /api/public/kelas` - List classes
- `GET /api/public/siswa?kelas=` - List students by class
- `POST /api/device/status` - Check device registration
- `POST /api/device/register` - Register device to student

## GPS Location

The app requests `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION` on Android, and `NSLocationWhenInUseUsageDescription` on iOS. Location accuracy must be within 200 meters and within the school radius (default 150m) for attendance to be valid.

## Notes

- Default school location is set to SMKN 7 Surabaya (lat: -7.251455, lng: 112.731227) via the backend settings.
- Radius default is 150 meters.
- Change these in the backend at `/pengaturan` (admin) or directly in the database.
