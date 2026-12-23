import 'dart:convert';
import 'dart:io' show HttpClient, SecurityContext, X509Certificate;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user.dart';
import '../models/leave_model.dart';
import '../models/rekap_model.dart';
import '../models/setting_model.dart';

import 'security_service.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  final http.Client _client = http.Client();
  // Default base URL disimpan terobfuscasi di bintang (lihat security_service.dart)
  // dan baru dikonversi ke plaintext saat runtime, bersama `flutter build --obfuscate`
  // sebagai perlindungan tambahan terhadap reverse engineering.
  String _baseUrl = SecurityService.defaultBaseUrl;
  String get baseUrl => _baseUrl;

  /// Builder klien HTTP dengan certificate pinning (opsional).
  ///
  /// Digunakan hanya setelah team memiliki sertifikat SSL production backend.
  /// `dart:io.X509Certificate` mengekspos sidik jari SHA-1 (cert.sha1), sehingga
  /// pin ini adalah sidik jari SHA-1 hex (tanpa titik dua) dari sertifikat
  /// production, contoh:
  ///   keytool -printcert -file backend_production.pem | grep SHA1
  ///
  /// Default [_client] sengaja TIDAK dipin agar aplikasi tetap berjalan
  /// out of the box. Aktifkan pinning dengan mengganti pemakaian `_client`
  /// pada endpoint yang perlu, contoh:
  ///   final client = ApiService.pinnedClient(
  ///     pinnedSha1: ['a1b2c3d4...'], // ganti dengan SHA-1 production
  ///   );
  static IOClient pinnedClient({required List<String> pinnedSha1}) {
    final normalizedPins = pinnedSha1
        .map((pin) => pin.replaceAll(':', '').replaceAll('-', '').toLowerCase())
        .toSet();

    final context = SecurityContext();
    // Setelah file PEM sertifikat production disertakan ke aplikasi,
    // aktifkan trust store terpaku (diaktifkan tim, contoh):
    //   context.setTrustedCertificates(
    //     File('assets/certs/backend_production.pem').readAsBytesSync(),
    //   );

    final client = HttpClient(context: context)
      ..badCertificateCallback = (X509Certificate cert, String host, int port) {
        // cocokkan sidik jari SHA-1 sertifikat yang disajikan server dengan pin
        // yang diharapkan. Jika tidak cocok, koneksi HTTPS ditolak.
        final fingerprint = cert.sha1
            .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
            .join()
            .toLowerCase();
        return normalizedPins.contains(fingerprint);
      };

    return IOClient(client);
  }

  // Endpoints
  // Endpoint sensitif disimpan terobfuscasi di SecurityService dan didekripsi
  // saat getter diakses pada runtime (bukan plaintext di bintang).
  static String get loginEndpoint => SecurityService.loginEndpoint;
  static String get meEndpoint => SecurityService.meEndpoint;
  static String get absenEndpoint => SecurityService.absenEndpoint;
  static const String configEndpoint = '/api/config';
  static const String kelasEndpoint = '/api/public/kelas';
  static const String siswaEndpoint = '/api/public/siswa';
  static String get deviceStatusEndpoint => SecurityService.deviceStatusEndpoint;
  static String get deviceRegisterEndpoint => SecurityService.deviceRegisterEndpoint;
  static const String riwayatEndpoint = '/api/riwayat';
  static const String resetRequestEndpoint = '/api/reset/request';
  static const String resetConfirmEndpoint = '/api/reset/confirm';

  // Izin / sakit
  static const String izinAjukanEndpoint = '/api/izin/ajukan';
  static const String izinSayaEndpoint = '/api/izin/saya';
  static const String izinListEndpoint = '/api/izin';
  static const String izinDecideEndpoint = '/api/izin/';

  // Rekap & export
  static const String rekapEndpoint = '/api/rekap';
  static const String exportRekapEndpoint = '/export/rekap.';

  // Admin master data
  static const String adminEndpoint = '/api/admin';
  static const String pengaturanEndpoint = '/api/admin/pengaturan';
  static const String dbStatusEndpoint = '/api/admin/db';
  static const String dbToggleEndpoint = '/api/admin/db/toggle';
  static const String dbSyncEndpoint = '/api/admin/db/sync';
  static const String supabasePullEndpoint = '/api/admin/supabase/pull';
  static const String logEndpoint = '/api/admin/log';
  static const String alpaEndpoint = '/api/admin/alpa';
  static const String checkInactiveEndpoint = '/api/admin/check-inactive';
  static const String qrRegenEndpoint = '/api/admin/qr/regenerate';
  static const String logoutEndpoint = '/api/logout';
  static const String qrImageEndpoint = '/qr.svg';
  static const String waliEndpoint = '/api/wali';

  String? _token;
  User? _user;

  String? get token => _token;
  User? get user => _user;
  bool get isAuthenticated => _token != null;

  Future<void> saveToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', token);
  }

  Future<void> saveUser(User user) async {
    _user = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_user', jsonEncode(user.toJson()));
  }

  Future<bool> loadStoredAuth() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');
    final userStr = prefs.getString('auth_user');
    if (token != null && userStr != null) {
      _token = token;
      _user = User.fromJson(jsonDecode(userStr) as Map<String, dynamic>);
      return true;
    }
    return false;
  }

  Future<void> clearAuth() async {
    _token = null;
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('auth_user');
  }

  /// Muat base URL yang tersimpan (mis. IP komputer server Flutter).
  /// Jika belum ada, gunakan default per platform: pada Flutter Web ini akan
  /// sama origin dengan layanan Dart, pada native adalah emulator Android.
  Future<void> initBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('base_url');
    if (saved != null && saved.isNotEmpty) {
      _baseUrl = saved;
    } else {
      _baseUrl = SecurityService.defaultBaseUrl;
    }
  }

  /// Simpan base URL baru (contoh: http://192.168.1.10:5000).
  Future<void> setBaseUrl(String url) async {
    _baseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('base_url', url);
  }

  Map<String, String> _headers({bool auth = false}) {
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth && _token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  // ------------------------------------------------------------------ auth
  Future<Map<String, dynamic>> login(String username, String password) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$loginEndpoint'),
      headers: _headers(),
      body: jsonEncode({'username': username, 'password': password}),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> me() async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$meEndpoint'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> requestReset(String username) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$resetRequestEndpoint'),
      headers: _headers(),
      body: jsonEncode({'username': username}),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> confirmReset({
    required String username,
    required String code,
    required String newPassword,
  }) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$resetConfirmEndpoint'),
      headers: _headers(),
      body: jsonEncode({
        'username': username,
        'code': code,
        'new_password': newPassword,
      }),
    );
    return _handleResponse(response);
  }

  // ------------------------------------------------------------------ public (siswa, tanpa login)
  Future<Map<String, dynamic>> getConfig() async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$configEndpoint'),
      headers: _headers(),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> getKelas() async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$kelasEndpoint'),
      headers: _headers(),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> getSiswaByKelas(String kelas) async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$siswaEndpoint?kelas=${Uri.encodeComponent(kelas)}'),
      headers: _headers(),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> checkDeviceStatus(String deviceId) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$deviceStatusEndpoint'),
      headers: _headers(),
      body: jsonEncode({'device_id': deviceId}),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> registerDevice(
    String deviceId,
    String kelas,
    String absenNo,
    String nis,
  ) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$deviceRegisterEndpoint'),
      headers: _headers(),
      body: jsonEncode({
        'device_id': deviceId,
        'kelas': kelas,
        'absen_no': absenNo,
        'nis': nis,
      }),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> submitAbsen({
    required String deviceId,
    required String qr,
    required double lat,
    required double lng,
    required double accuracy,
    bool mock = false,
    bool rootDetected = false,
    bool mockLocation = false,
    bool locationInjected = false,
  }) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$absenEndpoint'),
      headers: _headers(),
      body: jsonEncode({
        'device_id': deviceId,
        'qr': qr,
        'lat': lat,
        'lng': lng,
        'accuracy': accuracy,
        if (mock) 'mock': true,
        if (rootDetected) 'root_detected': true,
        if (mockLocation) 'mock_location': true,
        if (locationInjected) 'location_injected': true,
      }),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> getRiwayat(String deviceId) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$riwayatEndpoint'),
      headers: _headers(),
      body: jsonEncode({'device_id': deviceId}),
    );
    return _handleResponse(response);
  }

  // ------------------------------------------------------------------ izin / sakit
  Future<Map<String, dynamic>> ajukanIzin({
    required String deviceId,
    required String type, // 'Izin' | 'Sakit'
    required String date,
    required String reason,
  }) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$izinAjukanEndpoint'),
      headers: _headers(),
      body: jsonEncode({
        'device_id': deviceId,
        'type': type,
        'date': date,
        'reason': reason,
      }),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> getIzinSaya(String deviceId) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$izinSayaEndpoint'),
      headers: _headers(),
      body: jsonEncode({'device_id': deviceId}),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> getIzinList() async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$izinListEndpoint'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> waliData() async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$waliEndpoint'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> decideIzin(String id, String status) async {
    final response = await _client.put(
      Uri.parse('$_baseUrl$izinDecideEndpoint$id'),
      headers: _headers(auth: true),
      body: jsonEncode({'status': status}),
    );
    return _handleResponse(response);
  }

  // ------------------------------------------------------------------ rekap
  Future<RekapResult> getRekap({
    String? date,
    String? kelas,
    String? jurusan,
    bool terlambat = false,
  }) async {
    final query = <String, String>{};
    if (date != null) query['date'] = date;
    if (kelas != null && kelas.isNotEmpty) query['kelas'] = kelas;
    if (jurusan != null && jurusan.isNotEmpty) query['jurusan'] = jurusan;
    if (terlambat) query['terlambat'] = '1';

    final uri = Uri.parse('$_baseUrl$rekapEndpoint').replace(queryParameters: query);
    final response = await _client.get(uri, headers: _headers(auth: true));
    final data = _handleResponse(response);
    return RekapResult.fromJson(data as Map<String, dynamic>);
  }

  Future<List<int>> exportRekap({
    required String format, // 'xlsx' | 'pdf'
    String? date,
    String? kelas,
    String? jurusan,
  }) async {
    final query = <String, String>{};
    if (date != null) query['date'] = date;
    if (kelas != null && kelas.isNotEmpty) query['kelas'] = kelas;
    if (jurusan != null && jurusan.isNotEmpty) query['jurusan'] = jurusan;

    final uri = Uri.parse('$_baseUrl$exportRekapEndpoint$format').replace(queryParameters: query);
    final response = await _client.get(uri, headers: _headers(auth: true));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw ApiException(
      'Gagal mengekspor rekap ($format)',
      statusCode: response.statusCode,
      body: null,
    );
  }

  // ------------------------------------------------------------------ admin master data
  Future<Map<String, dynamic>> adminList(String entity) async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$adminEndpoint/$entity'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> adminAdd(String entity, Map<String, dynamic> data) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$adminEndpoint/$entity'),
      headers: _headers(auth: true),
      body: jsonEncode(data),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> adminEdit(String entity, String id, Map<String, dynamic> data) async {
    final response = await _client.put(
      Uri.parse('$_baseUrl$adminEndpoint/$entity/$id'),
      headers: _headers(auth: true),
      body: jsonEncode(data),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> adminDelete(String entity, String id) async {
    final response = await _client.delete(
      Uri.parse('$_baseUrl$adminEndpoint/$entity/$id'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> adminImport(List<int> bytes, String filename) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$_baseUrl$adminEndpoint/import'),
    );
    request.headers['Authorization'] = 'Bearer $_token';
    request.files.add(http.MultipartFile.fromBytes(
      'file',
      bytes,
      filename: filename,
    ));
    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    return _handleResponse(response);
  }

  // ------------------------------------------------------------------ pengaturan & QR
  Future<SchoolSetting> getPengaturan() async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$pengaturanEndpoint'),
      headers: _headers(auth: true),
    );
    final data = _handleResponse(response);
    return SchoolSetting.fromJson(data as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> putPengaturan(SchoolSetting setting) async {
    final response = await _client.put(
      Uri.parse('$_baseUrl$pengaturanEndpoint'),
      headers: _headers(auth: true),
      body: jsonEncode(setting.toJson()),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> regenerateQR() async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$qrRegenEndpoint'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  // ------------------------------------------------------------------ database & monitoring
  Future<Map<String, dynamic>> dbStatus() async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$dbStatusEndpoint'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> dbToggle(String node, bool down) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$dbToggleEndpoint'),
      headers: _headers(auth: true),
      body: jsonEncode({'node': node, 'down': down}),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> dbSync() async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$dbSyncEndpoint'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> supabasePull() async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$supabasePullEndpoint'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> getLogs() async {
    final response = await _client.get(
      Uri.parse('$_baseUrl$logEndpoint'),
      headers: _headers(auth: true),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> prosesAlpa({String? date}) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$alpaEndpoint'),
      headers: _headers(auth: true),
      body: jsonEncode({'date': date}),
    );
    return _handleResponse(response);
  }

  Future<Map<String, dynamic>> checkInactive({int days = 3}) async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$checkInactiveEndpoint'),
      headers: _headers(auth: true),
      body: jsonEncode({'days': days}),
    );
    return _handleResponse(response);
  }

  /// Logout server-side: hapus cookie sesi, lalu hapus auth lokal.
  Future<Map<String, dynamic>> logout() async {
    final response = await _client.post(
      Uri.parse('$_baseUrl$logoutEndpoint'),
      headers: _headers(auth: true),
    );
    await clearAuth();
    return _handleResponse(response);
  }

  // ------------------------------------------------------------------ helper
  dynamic _handleResponse(http.Response response) {
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    throw ApiException(
      body['message'] ?? 'Terjadi kesalahan',
      statusCode: response.statusCode,
      body: body,
    );
  }
}

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? body;

  ApiException(this.message, {this.statusCode, this.body});

  @override
  String toString() => 'ApiException: $message (status: $statusCode)';
}
