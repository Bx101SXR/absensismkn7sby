import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:sihadir_backend/server_handler.dart';
import 'package:sihadir_backend/sihadir_service.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late SihadirService service;
  late HttpServer server;
  late String baseUrl;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sihadir_srv_test_');
    service = await SihadirService.openAt(tempDir.path, demoMode: true);
    final handler = SihadirHttpHandler(service);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';
    server.listen(handler.handle);
  });

  tearDown(() async {
    await server.close(force: true);
    await service.store.closeAll();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('End-to-end REST API: Student device bind + absen + Staff login + Rekap + Role guard', () async {
    // 1. Public config & kelas
    final cfg = jsonDecode((await http.get(Uri.parse('$baseUrl/api/config'))).body);
    expect(cfg['ok'], isTrue);

    final kelasRes = jsonDecode((await http.get(Uri.parse('$baseUrl/api/public/kelas'))).body);
    expect(kelasRes['kelas'], contains('X RPL 1'));

    final siswaRes = jsonDecode((await http.get(Uri.parse('$baseUrl/api/public/siswa?kelas=X%20RPL%201'))).body);
    final firstId = (siswaRes['siswa'] as List).first['id'].toString();

    // 2. Register device & submit absen
    const devId = 'android-device-001';
    final reg = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/device/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': devId, 'student_id': firstId}),
    )).body);
    expect(reg['ok'], isTrue);

    // Admin login to get QR token
    final adminLogin = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': 'admin', 'password': 'admin123'}),
    )).body);
    expect(adminLogin['ok'], isTrue);
    final adminToken = adminLogin['token'].toString();

    final peng = jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/admin/pengaturan'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body);
    final qrToken = peng['qr_token'].toString();

    // Student submits attendance
    final absen = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'device_id': devId,
        'qr': qrToken,
        'lat': -7.2575,
        'lng': 112.7521,
        'accuracy': 10.0,
      }),
    )).body);
    expect(absen['ok'], isTrue);

    // 3. Guru RPL login -> sees only RPL, rejected on Admin endpoint (NFR-05 / UT-14)
    final guruLogin = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': 'guru_rpl', 'password': 'guru123'}),
    )).body);
    final guruToken = guruLogin['token'].toString();

    final rekap = jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/rekap'),
      headers: {'Authorization': 'Bearer $guruToken'},
    )).body);
    expect((rekap['rows'] as List).every((r) => r['jurusan'] == 'RPL'), isTrue);

    final forbidden = await http.get(
      Uri.parse('$baseUrl/api/admin/pengaturan'),
      headers: {'Authorization': 'Bearer $guruToken'},
    );
    expect(forbidden.statusCode, 403);

    // 4. PDF & Excel export endpoints
    final pdfResp = await http.get(
      Uri.parse('$baseUrl/export/rekap.pdf'),
      headers: {'Authorization': 'Bearer $adminToken'},
    );
    expect(pdfResp.statusCode, 200);
    expect(pdfResp.bodyBytes.length, greaterThan(100));
  });

  test('Single-use QR auto-rotates after 1 student & student kelas/jurusan stay unchanged', () async {
    final adminLogin = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': 'admin', 'password': 'admin123'}),
    )).body);
    final adminToken = adminLogin['token'].toString();

    final beforeStudents = List<Map<String, dynamic>>.from(jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/admin/students'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body)['rows'] as List);

    final s1 = beforeStudents[0];
    final s2 = beforeStudents[1];
    const dev1 = 'device-rotate-111';
    const dev2 = 'device-rotate-222';

    await http.post(
      Uri.parse('$baseUrl/api/device/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev1, 'student_id': s1['id']}),
    );
    await http.post(
      Uri.parse('$baseUrl/api/device/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev2, 'student_id': s2['id']}),
    );

    final qr1 = jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/admin/qr'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body)['qr_token'].toString();

    // Student 1 scans qr1 -> succeeds and rotates QR
    final abs1 = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev1, 'qr': qr1, 'lat': -7.2575, 'lng': 112.7521}),
    )).body);
    expect(abs1['ok'], isTrue);
    expect(abs1['qr_rotated'], isTrue);

    final qr2 = jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/admin/qr'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body)['qr_token'].toString();
    expect(qr2, isNot(qr1));

    // Student 2 tries old qr1 -> rejected!
    final abs2Old = await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev2, 'qr': qr1, 'lat': -7.2575, 'lng': 112.7521}),
    );
    expect(abs2Old.statusCode, 422);

    // Student 2 scans new qr2 -> succeeds!
    final abs2New = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev2, 'qr': qr2, 'lat': -7.2575, 'lng': 112.7521}),
    )).body);
    expect(abs2New['ok'], isTrue);

    // Student kelas & jurusan remain identical
    final afterStudents = List<Map<String, dynamic>>.from(jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/admin/students'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body)['rows'] as List);
    expect(afterStudents.length, beforeStudents.length);
    for (var i = 0; i < beforeStudents.length; i++) {
      expect(afterStudents[i]['kelas'], beforeStudents[i]['kelas']);
      expect(afterStudents[i]['jurusan'], beforeStudents[i]['jurusan']);
    }
  });
}
