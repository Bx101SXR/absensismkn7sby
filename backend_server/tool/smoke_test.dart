import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:sihadir_backend/server_handler.dart';
import 'package:sihadir_backend/sihadir_service.dart';

/// Skrip Smoke Test SIHADIR untuk memverifikasi kesiapan lingkungan deployment.
/// Jalankan terhadap server lokal sementara (default) atau target URL via env SIHADIR_URL.
Future<void> main() async {
  final externalUrl = Platform.environment['SIHADIR_URL'];
  Directory? tempDir;
  SihadirService? service;
  HttpServer? server;
  late String baseUrl;

  if (externalUrl != null && externalUrl.trim().isNotEmpty) {
    baseUrl = externalUrl.trim().replaceAll(RegExp(r'/+$'), '');
  } else {
    tempDir = await Directory.systemTemp.createTemp('sihadir_smoke_');
    service = await SihadirService.openAt(tempDir.path, demoMode: true);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(SihadirHttpHandler(service).handle);
    baseUrl = 'http://127.0.0.1:${server.port}';
  }

  print('=== SIHADIR SMOKE TEST ($baseUrl) ===');
  try {
    // 1. Public config
    final cfgResp = await http.get(Uri.parse('$baseUrl/api/config'));
    final cfg = jsonDecode(cfgResp.body) as Map<String, dynamic>;
    assert(cfgResp.statusCode == 200 && cfg['ok'] == true);
    print('[PASS] GET /api/config -> ${cfg['school']} (cutoff ${cfg['cutoff']})');

    // 2. Public kelas
    final kelasResp = await http.get(Uri.parse('$baseUrl/api/public/kelas'));
    final kelas = jsonDecode(kelasResp.body) as Map<String, dynamic>;
    assert(kelasResp.statusCode == 200 && (kelas['kelas'] as List).isNotEmpty);
    print('[PASS] GET /api/public/kelas -> ${(kelas['kelas'] as List).length} kelas');

    // 3. Admin login
    final loginResp = await http.post(
      Uri.parse('$baseUrl/api/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': 'admin', 'password': 'admin123'}),
    );
    final login = jsonDecode(loginResp.body) as Map<String, dynamic>;
    assert(loginResp.statusCode == 200 && login['ok'] == true);
    final token = login['token'].toString();
    print('[PASS] POST /api/login (admin) -> JWT diterima');

    // 4. QR & Multi-Node DB
    final qrResp = await http.get(
      Uri.parse('$baseUrl/api/admin/qr'),
      headers: {'Authorization': 'Bearer $token'},
    );
    final qr = jsonDecode(qrResp.body) as Map<String, dynamic>;
    assert(qrResp.statusCode == 200 && qr['qr_token'].toString().startsWith('SIHADIR-'));
    print('[PASS] GET /api/admin/qr -> ${qr['qr_token']}');

    final dbResp = await http.get(
      Uri.parse('$baseUrl/api/admin/db'),
      headers: {'Authorization': 'Bearer $token'},
    );
    final db = jsonDecode(dbResp.body) as Map<String, dynamic>;
    assert(dbResp.statusCode == 200 && db['active'] == 'lokal');
    print('[PASS] GET /api/admin/db -> active=${db['active']} (${(db['nodes'] as List).length} nodes)');

    // 5. Rekap
    final rekapResp = await http.get(
      Uri.parse('$baseUrl/api/rekap'),
      headers: {'Authorization': 'Bearer $token'},
    );
    final rekap = jsonDecode(rekapResp.body) as Map<String, dynamic>;
    assert(rekapResp.statusCode == 200 && rekap['ok'] == true);
    print('[PASS] GET /api/rekap -> ${(rekap['rows'] as List).length} siswa');

    print('=== SMOKE TEST SELESAI: SEMUA CHECK LULUS ===');
  } finally {
    await server?.close(force: true);
    await service?.store.closeAll();
    if (tempDir != null && await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  }
}
