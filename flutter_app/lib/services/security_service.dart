import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:geolocator/geolocator.dart';

/// Kunci XOR fixed untuk obfusasi string sensitif di dalam bintang aplikasi.
const _kObfuscationKey = 'sihadir-anti-re-v1';

/// Obfusasi [input] dengan XOR sederhana agar string sensitif (mis. default
/// base URL) tidak tersimpan sebagai plaintext di bintang. Gabungkan dengan
/// build Flutter `--obfuscate` (contoh: `flutter build apk --obfuscate`) untuk
/// perlindungan tambahan terhadap reverse engineering.
List<int> obfuscate(String input) {
  final key = _kObfuscationKey.codeUnits;
  return input
      .codeUnits
      .asMap()
      .entries
      .map((entry) => entry.value ^ key[entry.key % key.length])
      .toList();
}

/// Kembalikan string asli dari hasil [obfuscate].
String deobfuscate(List<int> bytes) {
  final key = _kObfuscationKey.codeUnits;
  return String.fromCharCodes(
    bytes
        .asMap()
        .entries
        .map((entry) => entry.value ^ key[entry.key % key.length]),
  );
}

/// Contoh: default base URL disimpan terobfuscasi, bukan plaintext di bintang.
List<int> get kObfuscatedDefaultBaseUrl => obfuscate('http://10.0.2.2:5000');
String get defaultBaseUrlFromObfuscated => deobfuscate(kObfuscatedDefaultBaseUrl);

/// MethodChannel ke sisi native Android ('sihadir/security').
/// Handler native harus terdaftar di sisi Android (MainActivity) agar
/// panggilan ini menjawab; tanpa handler panggilan gagal dan diperlakukan
/// sebagai kondisi berisiko.
final MethodChannel _securityChannel = const MethodChannel('sihadir/security');

/// Apakah build native dapat di-debug (flag android:debuggable).
Future<bool> get isDebuggableNative async {
  try {
    final result = await _securityChannel.invokeMethod<bool>('isDebuggable');
    return result == true;
  } catch (_) {
    return true; // tidak ada jawaban dari native = anggap berisiko
  }
}

/// Hash tanda tangan aplikasi dari sisi native (signature APK/keystore).
Future<String?> get signatureHashNative async {
  try {
    return await _securityChannel.invokeMethod<String>('signatureHash');
  } catch (_) {
    return null;
  }
}

/// Diisi tim setelah menghasilkan keystore release (contoh: SHA-256 sidik jari
/// sertifikat signing production). null = pemeriksaan tanda tangan dilewati
/// (belum diatur). Setelah diatur, hanya build yang ditandatangani dengan
/// keystore yang sama yang diizinkan berjalan.
const String? kExpectedSignatureHash = null;

/// Hasil verifikasi integritas sebelum aplikasi diizinkan berjalan.
class SecurityVerdict {
  final bool ok;
  final List<String> reasons;

  const SecurityVerdict({required this.ok, required this.reasons});
}

/// Hasil pemeriksaan root / jailbreak perangkat.
class RootCheckResult {
  final bool isRooted;
  final List<String> reasons;

  const RootCheckResult({required this.isRooted, required this.reasons});
}

/// Hasil pemeriksaan lokasi palsu / injeksi lokasi.
class MockLocationResult {
  final bool isMock;
  final List<String> reasons;

  const MockLocationResult({required this.isMock, required this.reasons});
}

/// Layanan keamanan lokasi dan perangkat untuk absensi.
///
/// Deteksi yang dilakukan (pada Android; non-Android mengembalikan aman):
/// - Root: binary su di path standar/PATH, build tags test-keys,
///   aplikasi manajemen root terpasang (Magisk, SuperSU, Xposed, dst).
/// - Lokasi palsu/injek: pengaturan ALLOW_MOCK_LOCATION aktif,
///   aplikasi pemalsu lokasi terpasang, lokasi yang terlalu lama (replay).
///
/// Catatan: Geolocator Position (lintas platform) tidak mengekspos isMock;
/// sisi server tetap memaksa kolom `isMock` dari perangkat jika dikirim klien.
class SecurityService {
  static const int _locationMaxAgeMinutes = 10;

  static const List<String> _suPaths = [
    '/system/bin/su',
    '/system/xbin/su',
    '/sbin/su',
    '/system/sbin/su',
    '/data/local/xbin/su',
    '/data/local/bin/su',
    '/system/sd/xbin/su',
    '/system/bin/failsafe/su',
    '/data/local/su',
    '/su/bin/su',
    '/system/etc/su',
    '/cache/su',
    '/data/su',
    '/vendor/bin/su',
  ];

  static const List<String> _rootPackages = [
    'com.topjohnwu.magisk',
    'com.noshufou.android.su',
    'com.koushikdutta.superuser',
    'com.thirdparty.superuser',
    'com.kingroot.kinguser',
    'com.kingouser.com',
    'com.devadvance.rootcloak',
    'com.devadvance.rootcloakplus',
    'de.robv.android.xposed.installer',
    'com.saurik.substrate',
    'com.zachspong.temprootremovez',
  ];

  static const List<String> _spoofPackages = [
    'com.incorporateapps.fakegps',
    'com.lexa.fakegps',
    'com.angellabs.fakegpsfree',
    'com.thekva.fakegpsroute',
    'com.simplybestsoftware.fakegps',
    'com.fakegps.fakegpslocation',
    'com.fakegps.go',
  ];

  static const List<String> _jailbreakPaths = [
    '/Applications/Cydia.app',
    '/Library/MobileSubstrate/MobileSubstrate.dylib',
    '/bin/bash',
    '/usr/sbin/sshd',
    '/etc/apt',
    '/private/var/installer',
  ];

  /// Deteksi perangkat yang di-root (Android) / di-jailbreak (iOS).
  /// Pada platform lain selalu aman.
  static Future<RootCheckResult> checkRoot() async {
    final reasons = <String>[];

    if (Platform.isAndroid) {
      // 1. Binary su di path standar.
      for (final path in _suPaths) {
        try {
          if (await File(path).exists()) {
            reasons.add('Binary su ditemukan di $path');
          }
        } catch (_) {}
      }

      // 2. su tersedia di PATH.
      try {
        final result = await Process.run('which', ['su']);
        if (result.exitCode == 0) {
          final out = result.stdout.trim();
          if (out.isNotEmpty) {
            reasons.add('su tersedia di PATH ($out)');
          }
        }
      } catch (_) {}

      // 3. Build tags / fingerprint test-keys (build custom yang mengindikasikan root).
      try {
        final android = await DeviceInfoPlugin().androidInfo;
        final tags = android.tags.trim();
        if (tags.contains('test-keys')) {
          reasons.add('Build tags mengandung test-keys');
        }
        final fp = android.fingerprint.toLowerCase();
        if (fp.contains('test-keys')) {
          reasons.add('Fingerprint mengandung test-keys');
        }
      } catch (_) {}

      // 4. Aplikasi manajemen root terpasang (best effort).
      try {
        final result = await Process.run('pm', ['list', 'packages']);
        if (result.exitCode == 0) {
          final output = result.stdout;
          for (final pkg in _rootPackages) {
            if (output.contains(pkg)) {
              reasons.add('Aplikasi root terdeteksi: $pkg');
            }
          }
        }
      } catch (_) {}
    } else if (Platform.isIOS) {
      // 5. Path jailbreak klasik pada iOS.
      for (final path in _jailbreakPaths) {
        try {
          if (await File(path).exists()) {
            reasons.add('Path jailbreak ditemukan di $path');
          }
        } catch (_) {}
      }
    }

    return RootCheckResult(isRooted: reasons.isNotEmpty, reasons: reasons);
  }

  /// Deteksi lokasi palsu / injeksi dari hasil Geolocator Position.
  static Future<MockLocationResult> checkMockLocation([Position? position]) async {
    final reasons = <String>[];
    var mocked = false;

    if (Platform.isAndroid) {
      // 1. Pengaturan "izinkan lokasi palsu" aktif di sistem.
      try {
        final result = await Process.run('settings', ['get', 'secure', 'mock_location']);
        final val = result.stdout.trim();
        if (val == '1') {
          mocked = true;
          reasons.add('Opsi lokasi palsu aktif di pengaturan sistem');
        }
      } catch (_) {}

      // 2. Aplikasi pemalsu lokasi terpasang.
      try {
        final result = await Process.run('pm', ['list', 'packages']);
        if (result.exitCode == 0) {
          final output = result.stdout;
          for (final pkg in _spoofPackages) {
            if (output.contains(pkg)) {
              mocked = true;
              reasons.add('Aplikasi pemalsu lokasi terdeteksi: $pkg');
            }
          }
        }
      } catch (_) {}
    }

    // 3. Lokasi terlalu lama (kemungkinan replay / injeksi lokasi rekaman).
    // Hanya ketika Position tersedia (saat startup belum ada lokasi, lalu).
    if (position != null) {
      final maxAge = DateTime.now().subtract(Duration(minutes: _locationMaxAgeMinutes));
      if (position.timestamp.isBefore(maxAge)) {
        mocked = true;
        reasons.add('Lokasi terlalu lama (kemungkinan injeksi/replay): ${position.timestamp}');
      }
    }

    return MockLocationResult(isMock: mocked, reasons: reasons);
  }

  /// Pemeriksaan integritas lokasi lengkap sebelum absensi dikirim.
  static Future<({RootCheckResult root, MockLocationResult mock})> checkIntegrity(
    [Position? position]
  ) async {
    final root = await checkRoot();
    final mock = await checkMockLocation(position);
    return (root: root, mock: mock);
  }

  /// Tolak menjalankan aplikasi dalam mode debug.
  static Future<void> assertReleaseMode() async {
    if (kDebugMode) {
      throw StateError(
        'Aplikasi dilarang dijalankan dalam mode debug (rilis wajib).',
      );
    }
  }

  /// Verifikasi integritas perangkat dan build sebelum UI ditampilkan.
  ///
  /// Gagal jika build debug, native dapat di-debug, tanda tangan tidak
  /// cocok (jika diatur), perangkat di-root, atau lokasi palsu terdeteksi.
  static Future<SecurityVerdict> assertDeviceIntegrity([Position? position]) async {
    final reasons = <String>[];

    if (kDebugMode) {
      reasons.add('Build berjalan dalam mode debug');
    }

    // Pemeriksaan native (debuggable + tanda tangan) hanya tersedia di Android,
    // karena handler MethodChannel 'sihadir/security' hanya terdaftar di
    // android/app/src/main/kotlin/.../MainActivity.kt. Pada iOS/web pemeriksaan
    // native dilewati (tidak dapat diverifikasi) sehingga aplikasi tidak
    // berhenti secara tiba-tiba di platform non-Android.
    if (Platform.isAndroid) {
      if (await isDebuggableNative) {
        reasons.add('Build native dapat di-debug (debuggable)');
      }

      if (kExpectedSignatureHash != null) {
        final hash = await signatureHashNative;
        if (hash == null || hash != kExpectedSignatureHash) {
          reasons.add(
            'Tanda tangan aplikasi tidak cocok (kemungkinan build ulang/repacked)',
          );
        }
      }
    }

    final integrity = await checkIntegrity(position);
    if (integrity.root.isRooted) {
      reasons.addAll(integrity.root.reasons.map((reason) => 'Root: $reason'));
    }
    if (integrity.mock.isMock) {
      reasons.addAll(integrity.mock.reasons.map((reason) => 'Lokasi palsu: $reason'));
    }

    if (reasons.isNotEmpty) {
      developer.log(
        'Security gate ditolak: ${reasons.join('; ')}',
        name: 'sihadir.security',
      );
    }

    return SecurityVerdict(ok: reasons.isEmpty, reasons: reasons);
  }
}
