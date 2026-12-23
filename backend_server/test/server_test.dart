import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sihadir_backend/crypto_utils.dart';
import 'package:sihadir_backend/location_service.dart';
import 'package:sihadir_backend/multi_node_store.dart';
import 'package:sihadir_backend/server_handler.dart';
import 'package:sihadir_backend/sihadir_service.dart';
import 'package:sihadir_backend/supabase_client.dart';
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
    await service.flushNotifications();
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
    final firstSiswa = (siswaRes['siswa'] as List).first as Map;
    // H2: endpoint publik tidak boleh membocorkan id internal siswa
    expect(firstSiswa.containsKey('id'), isFalse);

    // 2. Register device (wajib verifikasi NIS) & submit absen
    const devId = 'android-device-001';
    final reg = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/device/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'device_id': devId,
        'kelas': 'X RPL 1',
        'absen_no': firstSiswa['absen_no'].toString(),
        'nis': '24001',
      }),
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
        'lat': -7.2514,
        'lng': 112.7312,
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

  test('Student login: NISN + default password, wrong password rejected, change password', () async {
    const dev = 'siswa-login-dev-01';
    // Password awal = NISN (siswa belum pernah set password)
    final ok1 = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/student/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev, 'nisn': '24001', 'password': '24001'}),
    )).body);
    expect(ok1['ok'], isTrue);
    expect(ok1['student']['must_change'], isTrue);

    // Password salah ditolak (401)
    final bad = await http.post(
      Uri.parse('$baseUrl/api/student/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev, 'nisn': '24001', 'password': 'salah'}),
    );
    expect(bad.statusCode, 401);
    expect(jsonDecode(bad.body)['ok'], isFalse);

    // Ganti password
    final chg = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/student/password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev, 'old_password': '24001', 'new_password': 'rahasiaku'}),
    )).body);
    expect(chg['ok'], isTrue);

    // Password default lama kini ditolak
    final usingOld = await http.post(
      Uri.parse('$baseUrl/api/student/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev, 'nisn': '24001', 'password': '24001'}),
    );
    expect(usingOld.statusCode, 401);

    // Password baru diterima & tidak lagi must_change
    final ok2 = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/student/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev, 'nisn': '24001', 'password': 'rahasiaku'}),
    )).body);
    expect(ok2['ok'], isTrue);
    expect(ok2['student']['must_change'], isFalse);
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
      body: jsonEncode({'device_id': dev1, 'kelas': s1['kelas'], 'absen_no': s1['absen_no'].toString(), 'nis': s1['nis'].toString()}),
    );
    await http.post(
      Uri.parse('$baseUrl/api/device/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev2, 'kelas': s2['kelas'], 'absen_no': s2['absen_no'].toString(), 'nis': s2['nis'].toString()}),
    );

    final qr1 = jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/admin/qr'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body)['qr_token'].toString();

    // Student 1 scans qr1 -> succeeds and rotates QR
    final abs1 = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev1, 'qr': qr1, 'lat': -7.2514, 'lng': 112.7312}),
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
      body: jsonEncode({'device_id': dev2, 'qr': qr1, 'lat': -7.2514, 'lng': 112.7312}),
    );
    expect(abs2Old.statusCode, 422);

    // Student 2 scans new qr2 -> succeeds!
    final abs2New = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': dev2, 'qr': qr2, 'lat': -7.2514, 'lng': 112.7312}),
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

  test('Check-out (Pulang) and Holidays/Workdays for students', () async {
    final adminLogin = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'username': 'admin', 'password': 'admin123'}),
    )).body);
    final adminToken = adminLogin['token'].toString();

    final students = List<Map<String, dynamic>>.from(jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/admin/students'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body)['rows'] as List);
    const devId = 'device-checkout-123';
    await http.post(
      Uri.parse('$baseUrl/api/device/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': devId, 'kelas': students[0]['kelas'], 'absen_no': students[0]['absen_no'].toString(), 'nis': students[0]['nis'].toString()}),
    );

    // 1. Check-in at 06:50 on a Monday (2026-12-21)
    service.nowOverride = DateTime(2026, 12, 21, 6, 50, 0);
    final qrIn = await service.ensureQrToken();
    final resIn = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': devId, 'qr': qrIn, 'lat': -7.2514, 'lng': 112.7312}),
    )).body);
    expect(resIn['ok'], isTrue);
    expect(resIn['status'], 'Hadir');

    // 2. Check-out at 15:10 on same day -> records Pulang & rotates QR
    service.nowOverride = DateTime(2026, 12, 21, 15, 10, 0);
    final qrOut = await service.ensureQrToken();
    final resOut = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': devId, 'qr': qrOut, 'lat': -7.2514, 'lng': 112.7312}),
    )).body);
    expect(resOut['ok'], isTrue);
    expect(resOut['status'], 'Pulang');

    final rekap = jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/rekap?date=2026-12-21'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body);
    final firstRow = (rekap['rows'] as List).first;
    expect(firstRow['jam_pulang'], '15:10');

    // 3. Holiday blocks attendance & skips Proses Alpa
    await http.post(
      Uri.parse('$baseUrl/api/admin/holidays'),
      headers: {'Authorization': 'Bearer $adminToken', 'Content-Type': 'application/json'},
      body: jsonEncode({'date': '2026-12-25', 'name': 'Hari Natal'}),
    );
    service.nowOverride = DateTime(2026, 12, 25, 6, 50, 0);
    final qrHol = await service.ensureQrToken();
    final resHol = await http.post(
      Uri.parse('$baseUrl/api/absen'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': devId, 'qr': qrHol, 'lat': -7.2514, 'lng': 112.7312}),
    );
    expect(resHol.statusCode, 422);
    final alpaHol = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/admin/alpa'),
      headers: {'Authorization': 'Bearer $adminToken', 'Content-Type': 'application/json'},
      body: jsonEncode({'date': '2026-12-25'}),
    )).body);
    expect(alpaHol['alpa'], 0);

    // 4. Monthly Rekap & Student Summary
    final monthly = jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/rekap/bulanan?month=2026-12'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body);
    expect(monthly['ok'], isTrue);
    expect((monthly['rows'] as List).first['hadir'], 1);

    final summ = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/device/summary'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'device_id': devId}),
    )).body);
    expect(summ['ok'], isTrue);
    expect(summ['month']['hadir'], 1);

    // 5. Backup & Restore JSON
    final backup = jsonDecode((await http.get(
      Uri.parse('$baseUrl/api/admin/backup'),
      headers: {'Authorization': 'Bearer $adminToken'},
    )).body);
    expect(backup['ok'], isTrue);
    final restore = jsonDecode((await http.post(
      Uri.parse('$baseUrl/api/admin/restore'),
      headers: {'Authorization': 'Bearer $adminToken', 'Content-Type': 'application/json'},
      body: jsonEncode(backup),
    )).body);
    expect(restore['ok'], isTrue);
    expect((restore['restored'] as int), greaterThan(0));
  });

  test('Cloud Deployment: /health, Env AES/JWT keys, & Supabase auto-sync on boot/write', () async {
    // 1. Health check endpoint
    final health = jsonDecode((await http.get(Uri.parse('$baseUrl/health'))).body);
    expect(health['ok'], isTrue);

    // 2. Deterministic AES_KEY / JWT_KEY from env across restarts
    final dir1 = await Directory.systemTemp.createTemp('sihadir_env1_');
    final dir2 = await Directory.systemTemp.createTemp('sihadir_env2_');
    try {
      final c1 = await CryptoUtils.init(dir1.path, env: {
        'AES_KEY': 'my-fixed-secret-passphrase',
        'JWT_KEY': '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      });
      final c2 = await CryptoUtils.init(dir2.path, env: {
        'AES_KEY': 'my-fixed-secret-passphrase',
        'JWT_KEY': '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      });
      expect(c2.decryptText(c1.encryptText('62812345')), '62812345');
      expect(c2.jwtDecode(c1.jwtEncode({'sub': 'u1'})), isNotNull);
    } finally {
      await dir1.delete(recursive: true);
      await dir2.delete(recursive: true);
    }

    // 3. Supabase startup pull & write auto-mirror
    final remoteDb = <String, Map<String, Map<String, dynamic>>>{};
    final kelasRow = <String, dynamic>{
      'id': 'k_cloud_boot',
      'name': 'XII RPL 2',
      'jurusan': 'RPL',
      'active': '1',
      'deleted': 0,
      'updated_at': (DateTime.now().microsecondsSinceEpoch / 1000000.0) + 100,
    };
    kelasRow['row_hash'] = MultiNodeStore.makeHash('kelas', kelasRow);
    remoteDb['kelas'] = {'k_cloud_boot': kelasRow};

    final mockHttp = MockClient((req) async {
      final table = req.url.pathSegments.last;
      if (req.method == 'POST') {
        final row = jsonDecode(req.body) as Map<String, dynamic>;
        remoteDb.putIfAbsent(table, () => {})[row['id'].toString()] = row;
        return http.Response(jsonEncode([row]), 201);
      }
      if (req.method == 'GET') {
        return http.Response(jsonEncode((remoteDb[table] ?? {}).values.toList()), 200);
      }
      return http.Response('Method not allowed', 405);
    });

    final sb = SupabaseRestClient(
      baseUrl: 'https://example.supabase.co',
      apiKey: 'key',
      httpClient: mockHttp,
    );
    await service.initSupabaseSync(clientOverride: sb);
    expect(await service.store.get('kelas', 'k_cloud_boot'), isNotNull);

    await service.addHoliday('2026-12-31', 'Tahun Baru');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(remoteDb['holidays']?.values.any((h) => h['name'] == 'Tahun Baru'), isTrue);
  });

  test('WhatsApp OpenWA integration: chatId formatting, URL resolution, X-API-Key & send', () async {
    expect(SihadirService.formatOpenWaChatId('08123456789'), '628123456789@c.us');
    expect(SihadirService.formatOpenWaChatId('+62 812-3456-789'), '628123456789@c.us');
    expect(SihadirService.formatOpenWaChatId('628123456789@c.us'), '628123456789@c.us');
    expect(
      SihadirService.resolveWaUrl('openwa', 'https://openwa.example.com/'),
      'https://openwa.example.com/api/sessions/default/messages/send-text',
    );

    Map<String, dynamic>? receivedBody;
    String? receivedApiKey;
    String? receivedPath;
    final mockWa = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    mockWa.listen((req) async {
      if (req.method == 'GET' && req.uri.path == '/api/sessions') {
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'id': 'uuid-sess-001', 'name': 'default', 'status': 'ready'}));
        await req.response.close();
        return;
      }
      receivedPath = req.uri.path;
      receivedApiKey = req.headers.value('x-api-key');
      final raw = await utf8.decoder.bind(req).join();
      receivedBody = jsonDecode(raw) as Map<String, dynamic>;
      req.response.statusCode = 201;
      await req.response.close();
    });

    try {
      service.nowOverride = DateTime(2026, 12, 23, 7, 15);
      await service.setSetting('wa_provider', 'openwa');
      await service.setSetting('wa_gateway_url', 'http://127.0.0.1:${mockWa.port}');
      await service.setSetting('wa_gateway_token', 'owa_k1_test_secret');

      final stuList = await service.store.query('students');
      final stu = stuList[1];
      await service.registerDevice(
        deviceId: 'dev_wa_test_openwa',
        kelas: stu['kelas'].toString(),
        absenNo: stu['absen_no'].toString(),
        nis: stu['nis'].toString(),
      );
      final absenRes = await service.submitAbsen(
        deviceId: 'dev_wa_test_openwa',
        qr: await service.ensureQrToken(),
        geo: const GeoFix(lat: -7.2514, lng: 112.7312, accuracy: 10.0),
      );
      expect(absenRes.ok, isTrue);
      await service.flushNotifications();

      expect(receivedPath, '/api/sessions/uuid-sess-001/messages/send-text');
      expect(receivedApiKey, 'owa_k1_test_secret');
      expect(receivedBody?['chatId'], endsWith('@c.us'));
      expect(receivedBody?['text'], isNotEmpty);
    } finally {
      service.nowOverride = null;
      await service.setSetting('wa_provider', '');
      await service.setSetting('wa_gateway_url', '');
      await service.setSetting('wa_gateway_token', '');
      await mockWa.close(force: true);
    }
  });
}
