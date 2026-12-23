import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:geolocator/geolocator.dart';

/// Obfuskasi string sensitif per-string dengan kunci XOR unik.
///
/// Setiap instance menyimpan [key] dan [encoded] (hasil XOR). Plaintext
/// tidak pernah disimpan sebagai konstanta String; hanya direkonstruksi
/// saat [plaintext] diakses melalui [deobfuscate].
class StringObfuscator {
  /// Kunci XOR untuk string ini (unik per string, tidak dibagi dengan string lain).
  final List<int> key;

  /// Data terobfuscasi (hasil XOR antara plaintext dan [key]).
  final List<int> encoded;

  /// Obfuskasi [plaintext] dengan [key], menyimpan hasilnya sebagai [encoded].
  StringObfuscator(this.key, String plaintext)
      : encoded = _xor(plaintext.codeUnits, key);

  static List<int> _xor(List<int> data, List<int> key) {
    return data
        .asMap()
        .entries
        .map((entry) => entry.value ^ key[entry.key % key.length])
        .toList();
  }

  /// Dekripsi [encoded] dengan [key] ke string asli.
  static String deobfuscate(List<int> encoded, List<int> key) {
    return String.fromCharCodes(
      encoded
          .asMap()
          .entries
          .map((entry) => entry.value ^ key[entry.key % key.length]),
    );
  }

  /// Kembalikan plaintext (didekripsi pada saat getter diakses,
  /// tidak disimpan sebagai variabel String plaintext yang tersimpan).
  String get plaintext => deobfuscate(encoded, key);
}

/// Kunci dan data terobfuscasi untuk setiap string sensitif.
///
/// Tidak ada satu kunci untuk semua string: setiap string sensitif punya
/// kunci XOR sendiri. Semua kunci dan data terobfuscasi disimpan sebagai
/// konstanta List<int>, bukan plaintext String.
class _ObfuscatedStrings {
  // ------------------------------------------------------------------ URL
  // Default base URL (sebelumnya 'http://10.0.2.2:5000' sebagai plaintext).
  static const List<int> _kDefaultBaseUrlKey = [
    0x8d, 0x82, 0xab, 0x12, 0x8f, 0xbc, 0xca, 0x1b, 0x1a, 0x1f, 0x2b,
  ];
  static const List<int> _kDefaultBaseUrlEncoded = [
    0xe5, 0xf6, 0xdf, 0x62, 0xb5, 0x93, 0xe5, 0x2a, 0x2a, 0x31, 0x1b,
    0xa3, 0xb0, 0x85, 0x20, 0xb5, 0x89, 0xfa, 0x2b, 0x2a,
  ];

  static String get defaultBaseUrl => StringObfuscator.deobfuscate(
        _kDefaultBaseUrlEncoded,
        _kDefaultBaseUrlKey,
      );

  // ------------------------------------------------------------------ Endpoint API
  // Login
  static const List<int> _kLoginEndpointKey = [
    0xa7, 0x47, 0x84, 0x08, 0xb6, 0xf9, 0x58, 0x0c, 0xa6, 0x4d,
  ];
  static const List<int> _kLoginEndpointEncoded = [
    0x88, 0x26, 0xf4, 0x61, 0x99, 0x95, 0x37, 0x6b, 0xcf, 0x23,
  ];

  static String get loginEndpoint => StringObfuscator.deobfuscate(
        _kLoginEndpointEncoded,
        _kLoginEndpointKey,
      );

  // Absen
  static const List<int> _kAbsenEndpointKey = [
    0x0b, 0x14, 0xd9, 0x7e, 0xf3, 0xee, 0x85, 0xde, 0x84, 0x89,
  ];
  static const List<int> _kAbsenEndpointEncoded = [
    0x24, 0x75, 0xa9, 0x17, 0xdc, 0x8f, 0xe7, 0xad, 0xe1, 0xe7,
  ];

  static String get absenEndpoint => StringObfuscator.deobfuscate(
        _kAbsenEndpointEncoded,
        _kAbsenEndpointKey,
      );

  // Device register
  static const List<int> _kDeviceRegisterEndpointKey = [
    0xa3, 0x4b, 0x58, 0xc1, 0x14, 0xb7,
  ];
  static const List<int> _kDeviceRegisterEndpointEncoded = [
    0x8c, 0x2a, 0x28, 0xa8, 0x3b, 0xd3, 0xc6, 0x3d, 0x31, 0xa2,
    0x71, 0x98, 0xd1, 0x2e, 0x3f, 0xa8, 0x67, 0xc3, 0xc6, 0x39,
  ];

  static String get deviceRegisterEndpoint => StringObfuscator.deobfuscate(
        _kDeviceRegisterEndpointEncoded,
        _kDeviceRegisterEndpointKey,
      );

  // Device status
  static const List<int> _kDeviceStatusEndpointKey = [
    0x2e, 0x41, 0xaf, 0x6d, 0x4f, 0xfd, 0xf6, 0x84, 0x06, 0x19, 0xfd,
  ];
  static const List<int> _kDeviceStatusEndpointEncoded = [
    0x01, 0x20, 0xdf, 0x04, 0x60, 0x99, 0x93, 0xf2, 0x6f, 0x7a,
    0x98, 0x01, 0x32, 0xdb, 0x0c, 0x3b, 0x88, 0x85,
  ];

  static String get deviceStatusEndpoint => StringObfuscator.deobfuscate(
        _kDeviceStatusEndpointEncoded,
        _kDeviceStatusEndpointKey,
      );

  // Me
  static const List<int> _kMeEndpointKey = [
    0xbf, 0xe0, 0x7f, 0x14, 0xa1, 0x78, 0x01, 0x08, 0x76, 0xf9, 0x37,
  ];
  static const List<int> _kMeEndpointEncoded = [
    0x90, 0x81, 0x0f, 0x7d, 0x8e, 0x15, 0x64,
  ];

  static String get meEndpoint =>
      StringObfuscator.deobfuscate(_kMeEndpointEncoded, _kMeEndpointKey);

  // ------------------------------------------------------------------ MethodChannel
  // Nama MethodChannel ke sisi native Android ('sihadir/security').
  static const List<int> _kSecurityChannelKey = [
    0x5c, 0xa6, 0x6c, 0xcd, 0x4c, 0xc0, 0xa1, 0x42, 0x1b, 0xbd,
  ];
  static const List<int> _kSecurityChannelEncoded = [
    0x2f, 0xcf, 0x04, 0xac, 0x28, 0xa9, 0xd3, 0x6d, 0x68, 0xd8,
    0x3f, 0xd3, 0x1e, 0xa4, 0x38, 0xb9,
  ];

  static String get securityChannel => StringObfuscator.deobfuscate(
        _kSecurityChannelEncoded,
        _kSecurityChannelKey,
      );
}

/// Kunci XOR fixed untuk obfusasi string sensitif di dalam bintang aplikasi.
///
/// Dipertahankan untuk kompatibilitas mundur dengan [obfuscate] / [deobfuscate].
/// String sensitif baru seharusnya menggunakan [StringObfuscator] dengan kunci
/// per-string di [_ObfuscatedStrings], bukan kunci tunggal ini.
const _kObfuscationKey = 'sihadir-anti-re-v1';

/// Obfusasi [input] dengan XOR sederhana agar string sensitif tidak tersimpan
/// sebagai plaintext di bintang. Gabungkan dengan build Flutter `--obfuscate`
/// untuk perlindungan tambahan terhadap reverse engineering.
///
/// @deprecated Gunakan [StringObfuscator] dengan kunci per-string.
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
///
/// @deprecated Gunakan [StringObfuscator.deobfuscate].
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
/// @deprecated Gunakan [_ObfuscatedStrings.defaultBaseUrl].
List<int> get kObfuscatedDefaultBaseUrl => obfuscate(_ObfuscatedStrings.defaultBaseUrl);

/// Kembalikan default base URL yang didekripsi pada saat getter diakses
/// (plaintext tidak disimpan sebagai konstanta String).
String get defaultBaseUrlFromObfuscated => _ObfuscatedStrings.defaultBaseUrl;

/// MethodChannel ke sisi native Android.
/// Nama channel di-obfuskasi; plaintext 'sihadir/security' tidak tersimpan di bintang.
/// Handler native harus terdaftar di sisi Android (MainActivity) agar
/// panggilan ini menjawab; tanpa handler panggilan gagal dan diperlakukan
/// sebagai kondisi berisiko.
final MethodChannel _securityChannel = MethodChannel(_ObfuscatedStrings.securityChannel);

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

/// Daftar paket alat analisis / reverse-engineering yang dicurigai.
///
/// Tidak semua paket ini pasti terpasang di target; daftar ini digunakan
/// untuk mendeteksi keberadaan alat analisis pada perangkat Android.
/// Pemeriksaan hanya dilakukan pada Android (Platform.isAndroid).
const List<String> _analysisPackages = [
  // Frida
  'com.android.frida.server',
  'frida.server',
  'frida.gadget',
  'com.frida.frida',
  'com.re.frida',
  'frida',

  // Decompiler / alat analisis (Jadx, APKTool, dex2jar, dll)
  'jadx',
  'com.jadx',
  'org.jadx',
  'apktool',
  'com.apktool',
  'org.apktool',
  'dex2jar',
  'com.dex2jar',
  'org.dex2jar',

  // Accessibility service (sering digunakan untuk analisis / automasi UI)
  'accessibility',
  'com.accessibility',
  'com.android.accessibility',

  // Emulator
  'com.google.android.emulator',
  'com.android.emulator',
  'android.emulator',
  'com.genymotion',
  'com.genymobile.androgenizer',

  // AI / toolkit analisis mencurigakan
  'com.cyfrida',
  'objection',
  'com.objection',
  'frida-tools',
];

/// Layanan keamanan lokasi dan perangkat untuk absensi.
///
/// Deteksi yang dilakukan (pada Android; non-Android mengembalikan aman):
/// - Root: binary su di path standar/PATH, build tags test-keys,
///   aplikasi manajemen root terpasang (Magisk, SuperSU, Xposed, dst).
/// - Lokasi palsu/injek: pengaturan ALLOW_MOCK_LOCATION aktif,
///   aplikasi pemalsu lokasi terpasang, lokasi yang terlalu lama (replay).
/// - Alat analisis/RE: paket Frida, Jadx, APKTool, dex2jar, emulator,
///   accessibility service, dan toolkit AI mencurigaki terpasang.
///
/// Catatan: Geolocator Position (lintas platform) tidak mengekspos isMock;
/// sisi server tetap memaksa kolom `isMock` dari perangkat jika dikirim klien.
class SecurityService {
  static const int _locationMaxAgeMinutes = 10;

  /// Default base URL (plaintext didekripsi saat getter diakses).
  static String get defaultBaseUrl => _ObfuscatedStrings.defaultBaseUrl;

  /// Endpoint API sensitif (plaintext didekripsi saat getter diakses).
  static String get loginEndpoint => _ObfuscatedStrings.loginEndpoint;
  static String get absenEndpoint => _ObfuscatedStrings.absenEndpoint;
  static String get deviceRegisterEndpoint => _ObfuscatedStrings.deviceRegisterEndpoint;
  static String get deviceStatusEndpoint => _ObfuscatedStrings.deviceStatusEndpoint;
  static String get meEndpoint => _ObfuscatedStrings.meEndpoint;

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

  /// Pemeriksaan alat analisis / reverse-engineering yang terpasang pada perangkat.
  ///
  /// Memindai paket yang terpasang melalui `pm list packages` dan mengembalikan
  /// daftar paket analisis yang ditemukan. Hanya berjalan pada Android;
  /// iOS/web mengembalikan daftar kosong.
  static Future<List<String>> checkAnalysisTools() async {
    if (!Platform.isAndroid) {
      return <String>[];
    }

    final found = <String>[];
    try {
      final result = await Process.run('pm', ['list', 'packages']);
      if (result.exitCode == 0) {
        final output = result.stdout;
        for (final pkg in _analysisPackages) {
          if (output.contains(pkg)) {
            found.add(pkg);
          }
        }
      }
    } catch (_) {}

    return found;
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
  /// cocok (jika diatur), perangkat di-root, lokasi palsu terdeteksi, atau
  /// alat analisis/RE terpasang.
  ///
  /// Pemeriksaan native (debuggable + tanda tangan + alat analisis melalui
  /// pm) hanya tersedia di Android. Pada iOS/web pemeriksaan native dilewati
  /// sehingga aplikasi tidak berhenti secara tiba-tiba di platform non-Android.
  static Future<SecurityVerdict> assertDeviceIntegrity([Position? position]) async {
    final reasons = <String>[];

    if (kDebugMode) {
      reasons.add('Build berjalan dalam mode debug');
    }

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

      // Pemeriksaan alat analisis / reverse-engineering.
      final analysis = await checkAnalysisTools();
      if (analysis.isNotEmpty) {
        reasons.addAll(analysis.map((pkg) => 'Alat analisis terdeteksi: $pkg'));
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
