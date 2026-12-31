import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class StudentApi {
  static const String _envApiUrl = String.fromEnvironment('API_URL');
  static String get defaultUrl {
    if (_envApiUrl.isNotEmpty) return _envApiUrl.replaceAll(RegExp(r'/+$'), '');
    return (!kIsWeb && Platform.isAndroid) ? 'http://10.0.2.2:5000' : 'http://localhost:5000';
  }
  final http.Client client;

  StudentApi({http.Client? client}) : client = client ?? http.Client();

  Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('sihadir_server_url') ?? defaultUrl;
  }

  Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sihadir_server_url', url.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var dev = prefs.getString('sihadir_dev');
    if (dev == null || dev.length < 8) {
      dev = const Uuid().v4();
      await prefs.setString('sihadir_dev', dev);
    }
    return dev;
  }

  Future<void> resetDeviceSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sihadir_dev', const Uuid().v4());
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final base = await getBaseUrl();
    final resp = await client.get(Uri.parse('$base$path')).timeout(const Duration(seconds: 5));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final base = await getBaseUrl();
    final resp = await client
        .post(
          Uri.parse('$base$path'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(timeout);
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getConfig() => _get('/api/config');
  Future<List<String>> getPublicKelas() async {
    final r = await _get('/api/public/kelas');
    return List<String>.from(r['kelas'] as List? ?? []);
  }

  Future<List<Map<String, dynamic>>> getPublicSiswa(String kelas) async {
    final r = await _get('/api/public/siswa?kelas=${Uri.encodeComponent(kelas)}');
    return List<Map<String, dynamic>>.from(r['siswa'] as List? ?? []);
  }

  Future<Map<String, dynamic>> deviceStatus(String deviceId) =>
      _post('/api/device/status', {'device_id': deviceId});

  Future<Map<String, dynamic>> registerDevice(
    String deviceId,
    String kelas,
    String absenNo,
    String nis,
  ) =>
      _post('/api/device/register', {
        'device_id': deviceId,
        'kelas': kelas,
        'absen_no': absenNo,
        'nis': nis,
      });

  Future<Map<String, dynamic>> studentLogin(
    String deviceId,
    String nisn,
    String password,
  ) =>
      _post('/api/student/login', {
        'device_id': deviceId,
        'nisn': nisn,
        'password': password,
      });

  Future<Map<String, dynamic>> changePassword(
    String deviceId,
    String oldPassword,
    String newPassword,
  ) =>
      _post('/api/student/password', {
        'device_id': deviceId,
        'old_password': oldPassword,
        'new_password': newPassword,
      });

  Future<Map<String, dynamic>> submitAbsen({
    required String deviceId,
    required String qr,
    required double lat,
    required double lng,
    double accuracy = 10.0,
    bool mock = false,
  }) =>
      _post('/api/absen', {
        'device_id': deviceId,
        'qr': qr,
        'lat': lat,
        'lng': lng,
        'accuracy': accuracy,
        'mock': mock,
      });

  Future<List<Map<String, dynamic>>> getHistory(String deviceId) async {
    final r = await _post('/api/riwayat', {'device_id': deviceId});
    return List<Map<String, dynamic>>.from(r['riwayat'] as List? ?? []);
  }

  Future<Map<String, dynamic>> getSummary(String deviceId) =>
      _post('/api/device/summary', {'device_id': deviceId});

  Future<Map<String, dynamic>> submitIzin({
    required String deviceId,
    required String type,
    required String date,
    required String reason,
    String? imageB64,
  }) =>
      _post(
        '/api/izin/ajukan',
        {
          'device_id': deviceId,
          'type': type,
          'date': date,
          'reason': reason,
          if (imageB64 != null && imageB64.isNotEmpty) 'image_b64': imageB64,
        },
        // Unggah gambar surat bisa butuh waktu lebih lama.
        timeout: const Duration(seconds: 30),
      );

  Future<List<Map<String, dynamic>>> getMyIzin(String deviceId) async {
    final r = await _post('/api/izin/saya', {'device_id': deviceId});
    return List<Map<String, dynamic>>.from(r['izin'] as List? ?? []);
  }
}
