import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:excel/excel.dart' as excel_pkg;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:sihadir_backend/crypto_utils.dart';
import 'package:sihadir_backend/location_service.dart';
import 'package:sihadir_backend/multi_node_store.dart';
import 'package:sihadir_backend/qr_code.dart';
import 'package:sihadir_backend/supabase_client.dart';

late final MultiNodeStore store;
late final CryptoUtils crypto;
final Map<String, String> rateFailures = {};

Future<void> main() async {
  final baseDir = Directory.current.path.endsWith(p.join('backend_server'))
      ? p.dirname(Directory.current.path)
      : Directory.current.path;
  crypto = await CryptoUtils.init(baseDir);
  store = await MultiNodeStore.open(
    dataDir: p.join(baseDir, 'data'),
    crypto: crypto,
  );
  await seed();

  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 5000;
  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  print('SIHADIR Dart berjalan di http://localhost:$port');
  await for (final request in server) {
    handle(request).catchError((Object error, StackTrace stack) {
      print('SERVER ERROR: $error');
      try {
        jsonResponse(request, 500, {'ok': false, 'message': 'Kesalahan server'});
      } catch (_) {}
    });
  }
}

Future<void> seed() async {
  final defaults = <String, String>{
    'school_lat': '-7.2575',
    'school_lng': '112.7521',
    'radius_m': '150',
    'cutoff': '07:00',
    'school_name': 'SMKN 7 Surabaya',
    'supabase_url': '',
    'supabase_key': '',
    'wa_provider': '',
    'wa_url': '',
    'wa_token': '',
  };
  for (final entry in defaults.entries) {
    if (await store.one('settings', where: "id='${entry.key}'") == null) {
      await store.put('settings', {'id': entry.key, 'value': entry.value});
    }
  }
  if (await store.one('settings', where: "id='qr_token'") == null) {
    await store.put('settings', {
      'id': 'qr_token',
      'value': 'SIHADIR-${CryptoUtils.sha256String(DateTime.now().toIso8601String()).substring(0, 16)}',
    });
  }

  if ((await store.query('users')).isEmpty) {
    for (final entry in [
      ('X RPL 1', 'RPL'),
      ('XI RPL 1', 'RPL'),
      ('X TKJ 1', 'TKJ'),
    ]) {
      await store.put('kelas', {'name': entry.$1, 'jurusan': entry.$2, 'active': '1'});
    }
    var nis = 24001;
    String? firstStudentId;
    final demo = [
      ('RPL', 'X RPL 1', ['Ahmad Fauzi', 'Bella Safitri', 'Citra Lestari', 'Dimas Prakoso']),
      ('RPL', 'XI RPL 1', ['Eka Putra', 'Fitri Handayani', 'Galih Saputra']),
      ('TKJ', 'X TKJ 1', ['Hana Maharani', 'Indra Wijaya', 'Joko Susilo']),
    ];
    for (final group in demo) {
      var no = 1;
      for (final name in group.$3) {
        final id = await store.put('students', {
          'nis': nis.toString(),
          'name': name,
          'kelas': group.$2,
          'jurusan': group.$1,
          'absen_no': no.toString(),
          'wali_name': 'Wali ${name.split(' ').first}',
          'wali_phone': '62812000$nis',
          'guruwali_name': 'Guru Wali',
          'guruwali_phone': '628129990001',
          'active': '1',
        });
        firstStudentId ??= id;
        nis++;
        no++;
      }
    }
    await addUser('admin', 'admin123', 'admin', 'Administrator', null, null);
    await addUser('guru_rpl', 'guru123', 'guru', 'Guru RPL', 'RPL', null);
    await addUser('guru_tkj', 'guru123', 'guru', 'Guru TKJ', 'TKJ', null);
    await addUser('bk', 'bk12345', 'bk', 'Guru BK', null, null);
    await addUser('wali', 'wali123', 'wali', 'Wali Ahmad', null, firstStudentId);
  } else {
    // Migrasikan akun demo dari hash Werkzeug lama ke format PBKDF2 Dart.
    for (final entry in {
      'admin': 'admin123',
      'guru_rpl': 'guru123',
      'guru_tkj': 'guru123',
      'bk': 'bk12345',
      'wali': 'wali123',
    }.entries) {
      final u = await store.one('users', where: 'username=?', params: [entry.key]);
      if (u != null) {
        await store.update('users', u['id'] as String, {
          'pw_hash': CryptoUtils.hashPassword(entry.value),
        });
      }
    }
  }
}

Future<void> addUser(
  String username,
  String password,
  String role,
  String name,
  String? jurusan,
  String? studentId,
) async {
  await store.put('users', {
    'username': username,
    'pw_hash': CryptoUtils.hashPassword(password),
    'role': role,
    'name': name,
    'jurusan': jurusan,
    'phone': '6281200000',
    'student_id': studentId,
    'active': '1',
  });
}

Future<void> handle(HttpRequest request) async {
  for (final origin in ['*']) {
    request.response.headers.set('Access-Control-Allow-Origin', origin);
  }
  request.response.headers.set('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  request.response.headers.set('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
  if (request.method == 'OPTIONS') {
    request.response.statusCode = 204;
    await request.response.close();
    return;
  }

  final path = Uri.parse(request.uri.toString()).path;
  if (path.startsWith('/api/') || path.startsWith('/export/') || path == '/qr.svg') {
    await handleApi(request, path);
  } else {
    await serveStatic(request, path);
  }
}

Future<Map<String, dynamic>> readJson(HttpRequest request) async {
  try {
    final bytes = await request.fold<List<int>>(
      <int>[],
      (previous, chunk) => previous..addAll(chunk),
    );
    final body = utf8.decode(bytes);
    if (body.isEmpty) return {};
    return jsonDecode(body) as Map<String, dynamic>;
  } catch (_) {
    return {};
  }
}

Future<void> handleApi(HttpRequest request, String path) async {
  if (path == '/api/admin/import' && request.method == 'POST') {
    return importStudents(request);
  }
  final d = await readJson(request);
  final method = request.method;

  if (path == '/api/login' && method == 'POST') return login(request, d);
  if (path == '/api/me' && method == 'GET') return me(request);
  if (path == '/api/logout' && method == 'POST') {
    return jsonResponse(request, 200, {'ok': true});
  }
  if (path == '/api/reset/request' && method == 'POST') return resetRequest(request, d);
  if (path == '/api/reset/confirm' && method == 'POST') return resetConfirm(request, d);
  if (path == '/api/public/kelas' && method == 'GET') return publicKelas(request);
  if (path == '/api/public/siswa' && method == 'GET') return publicSiswa(request);
  if (path == '/api/config' && method == 'GET') return config(request);
  if (path == '/api/device/status' && method == 'POST') return deviceStatus(request, d);
  if (path == '/api/device/register' && method == 'POST') return deviceRegister(request, d);
  if (path == '/api/absen' && method == 'POST') return attendance(request, d);
  if (path == '/api/riwayat' && method == 'POST') return history(request, d);
  if (path == '/api/izin/ajukan' && method == 'POST') return leaveAdd(request, d);
  if (path == '/api/izin/saya' && method == 'POST') return leaveMine(request, d);
  if (path == '/api/izin' && method == 'GET') return leaveList(request);
  if (path.startsWith('/api/izin/') && method == 'PUT') {
    return leaveDecide(request, path.substring('/api/izin/'.length), d);
  }
  if (path == '/api/rekap' && method == 'GET') return rekap(request);
  if (path.startsWith('/export/rekap.') && method == 'GET') return exportRekap(request, path);
  if (path == '/api/wali' && method == 'GET') return wali(request);
  if (path == '/api/admin/pengaturan' && method == 'GET') return pengaturanGet(request);
  if (path == '/api/admin/pengaturan' && method == 'PUT') return pengaturanPut(request, d);
  if (path == '/qr.svg' && method == 'GET') return qr(request);
  if (path == '/api/admin/qr/regenerate' && method == 'POST') return qrRegenerate(request);
  if (path == '/api/admin/db' && method == 'GET') return dbStatus(request);
  if (path == '/api/admin/db/toggle' && method == 'POST') return dbToggle(request, d);
  if (path == '/api/admin/db/sync' && method == 'POST') return dbSync(request);
  if (path == '/api/admin/supabase/pull' && method == 'POST') return supabasePull(request);
  if (path == '/api/admin/log' && method == 'GET') return logStatus(request);
  if (path == '/api/admin/alpa' && method == 'POST') return processAlpa(request, d);
  if (path == '/api/admin/check-inactive' && method == 'POST') return checkInactive(request, d);
  if (path.startsWith('/api/admin/') && method == 'GET') return adminList(request, path);
  if (path.startsWith('/api/admin/') && method == 'POST') return adminAdd(request, path, d);
  if (path.startsWith('/api/admin/') && method == 'PUT') return adminEdit(request, path, d);
  if (path.startsWith('/api/admin/') && method == 'DELETE') return adminDelete(request, path);
  jsonResponse(request, 404, {'ok': false, 'message': 'Endpoint tidak ditemukan'});
}

String settingValue(String key) {
  // Store lookup is async, so use this only after setting is preloaded through async methods.
  return '';
}

Future<String> getSetting(String key) async {
  final row = await store.one('settings', where: 'id=?', params: [key]);
  return row?['value']?.toString() ?? '';
}

Future<void> sendWhatsApp(String phone, String message) async {
  final url = (Platform.environment['WA_GATEWAY_URL'] ??
          await getSetting('wa_url'))
      .trim();
  if (url.isEmpty) return;
  final provider = (Platform.environment['WA_PROVIDER'] ??
          await getSetting('wa_provider'))
      .toLowerCase();
  final token = Platform.environment['WA_GATEWAY_TOKEN'] ??
      await getSetting('wa_token');
  final body = provider == 'convia'
      ? {'to': phone, 'body': message}
      : {'to': phone, 'message': message};
  if (provider == 'baileys') body['phone'] = phone;
  final headers = <String, String>{
    'Content-Type': 'application/json',
    if (token.trim().isNotEmpty) 'Authorization': token.trim(),
  };
  await http.post(
    Uri.parse(url),
    headers: headers,
    body: jsonEncode(body),
  ).timeout(const Duration(seconds: 8));
}

Map<String, dynamic> publicUser(Map<String, dynamic> u) => {
      'id': u['id'],
      'username': u['username'],
      'name': u['name'],
      'role': u['role'],
      'jurusan': u['jurusan'],
    };

Map<String, dynamic>? authUser(HttpRequest request) {
  var token = request.headers.value('authorization');
  if (token != null && token.toLowerCase().startsWith('bearer ')) {
    token = token.substring(7);
  } else {
    token = null;
  }
  if (token == null) return null;
  final payload = crypto.jwtDecode(token);
  if (payload == null) return null;
  // Auth rows are read asynchronously in loginRequired; this helper is only for payload metadata.
  return payload;
}

Future<Map<String, dynamic>?> currentUser(HttpRequest request) async {
  final payload = authUser(request);
  if (payload == null) return null;
  final u = await store.get('users', payload['sub'] as String);
  if (u == null || u['deleted'] == 1 || u['active'] == '0') return null;
  return u;
}

Future<bool> requireRole(HttpRequest request, List<String> roles) async {
  final u = await currentUser(request);
  return u != null && (roles.isEmpty || roles.contains(u['role']));
}

Future<void> login(HttpRequest request, Map<String, dynamic> d) async {
  final username = (d['username']?.toString() ?? '').trim().toLowerCase();
  final password = d['password']?.toString() ?? '';
  final u = await store.one('users', where: 'username=?', params: [username]);
  final verified = u != null &&
      u['active'] != '0' &&
      CryptoUtils.verifyPassword(password, u['pw_hash']?.toString());
  if (!verified) {
    return jsonResponse(request, 401, {'ok': false, 'message': 'Username atau kata sandi salah'});
  }
  final token = crypto.jwtEncode({'sub': u['id'], 'role': u['role']});
  jsonResponse(request, 200, {'ok': true, 'user': publicUser(u), 'token': token});
}

Future<void> me(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  jsonResponse(request, 200, {'ok': true, 'user': publicUser(u)});
}

Future<void> resetConfirm(HttpRequest request, Map<String, dynamic> d) async {
  final username = (d['username']?.toString() ?? '').toLowerCase();
  final code = d['code']?.toString() ?? '';
  final u = await store.one('users', where: 'username=?', params: [username]);
  if (u == null) return jsonResponse(request, 400, {'ok': false, 'message': 'Kode atau akun tidak valid'});
  final reset = await store.one(
    'resets',
    where: 'username=? AND used=?',
    params: [username, '0'],
  );
  if (reset == null ||
      reset['token'] == null ||
      !CryptoUtils.verifyPassword(code, reset['token']?.toString())) {
    return jsonResponse(request, 400, {'ok': false, 'message': 'Kode reset tidak valid'});
  }
  final password = d['new_password']?.toString() ?? '';
  if (password.length < 6) {
    return jsonResponse(request, 400, {'ok': false, 'message': 'Kata sandi minimal 6 karakter'});
  }
  await store.update('users', u['id'] as String, {
    'pw_hash': CryptoUtils.hashPassword(password),
  });
  await store.update('resets', reset['id'] as String, {'used': '1'});
  jsonResponse(request, 200, {'ok': true, 'message': 'Kata sandi berhasil diubah'});
}

Future<void> resetRequest(HttpRequest request, Map<String, dynamic> d) async {
  final username = (d['username']?.toString() ?? '').toLowerCase();
  final u = await store.one('users', where: 'username=?', params: [username]);
  final out = <String, dynamic>{
    'ok': true,
    'message': 'Jika akun ditemukan, kode reset dikirim lewat WhatsApp.',
  };
  if (u != null) {
    final code = (Random.secure().nextInt(900000) + 100000).toString();
    await store.put('resets', {
      'username': username,
      'token': CryptoUtils.hashPassword(code),
      'used': '0',
    });
    final phone = u['phone']?.toString();
    if (phone != null && phone.isNotEmpty) {
      await sendWhatsApp(phone, 'Kode reset kata sandi SIHADIR: $code');
    }
    if (Platform.environment['SIHADIR_DEMO'] == '1') {
      out['demo_code'] = code;
    }
  }
  jsonResponse(request, 200, out);
}

Future<void> publicKelas(HttpRequest request) async {
  final rows = await store.query('kelas', orderBy: 'name');
  jsonResponse(request, 200, {'ok': true, 'rows': rows});
}

Future<void> publicSiswa(HttpRequest request) async {
  final kelas = request.uri.queryParameters['kelas'] ?? '';
  final rows = await store.query(
    'students',
    where: kelas.isEmpty ? '1=1' : 'kelas=?',
    params: kelas.isEmpty ? const [] : [kelas],
    orderBy: 'kelas, CAST(absen_no AS INTEGER)',
  );
  jsonResponse(request, 200, {'ok': true, 'rows': rows});
}

Future<void> config(HttpRequest request) async {
  jsonResponse(request, 200, {
    'ok': true,
    'school_name': await getSetting('school_name'),
    'school_lat': double.tryParse(await getSetting('school_lat')) ?? -7.2575,
    'school_lng': double.tryParse(await getSetting('school_lng')) ?? 112.7521,
    'radius_m': double.tryParse(await getSetting('radius_m')) ?? 150,
  });
}

Future<Map<String, dynamic>?> studentByDevice(String? deviceId) async {
  if (deviceId == null || deviceId.isEmpty) return null;
  return store.one('students', where: 'device_id=?', params: [deviceId]);
}

Future<void> deviceStatus(HttpRequest request, Map<String, dynamic> d) async {
  final student = await studentByDevice(d['device_id']?.toString());
  if (student == null) {
    return jsonResponse(request, 200, {'ok': true, 'registered': false});
  }
  jsonResponse(request, 200, {
    'ok': true,
    'registered': true,
    'student': {
      'name': student['name'],
      'kelas': student['kelas'],
      'absen_no': student['absen_no'],
    },
  });
}

Future<void> deviceRegister(HttpRequest request, Map<String, dynamic> d) async {
  final deviceId = d['device_id']?.toString() ?? '';
  final studentId = d['student_id']?.toString() ?? '';
  if (deviceId.length < 8) {
    return jsonResponse(request, 400, {'ok': false, 'message': 'ID perangkat tidak valid'});
  }
  if (await studentByDevice(deviceId) != null) {
    return jsonResponse(request, 409, {'ok': false, 'message': 'Perangkat sudah terdaftar'});
  }
  final student = await store.get('students', studentId);
  if (student == null || student['active'] == '0') {
    return jsonResponse(request, 404, {'ok': false, 'message': 'Data siswa tidak ditemukan'});
  }
  if (student['device_id']?.toString().isNotEmpty == true) {
    return jsonResponse(request, 409, {'ok': false, 'message': 'Siswa sudah terhubung ke perangkat lain'});
  }
  await store.update('students', studentId, {
    'device_id': deviceId,
    'last_active_at': DateTime.now().toIso8601String(),
  });
  jsonResponse(request, 200, {
    'ok': true,
    'student': {'name': student['name'], 'kelas': student['kelas']},
  });
}

String todayString() {
  final n = DateTime.now().toUtc().add(const Duration(hours: 7));
  return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

Future<void> attendance(HttpRequest request, Map<String, dynamic> d) async {
  final student = await studentByDevice(d['device_id']?.toString());
  if (student == null) {
    return jsonResponse(request, 428, {
      'ok': false,
      'message': 'Perangkat belum terdaftar.',
      'need_register': true,
    });
  }
  if (d['mock'] == true) {
    return jsonResponse(request, 422, {'ok': false, 'message': 'Lokasi palsu terdeteksi.', 'result': 'Ditolak'});
  }
  final qr = await getSetting('qr_token');
  if (d['qr']?.toString() != qr) {
    return jsonResponse(request, 422, {'ok': false, 'message': 'QR Code tidak valid.', 'result': 'Ditolak'});
  }
  final lat = double.tryParse(d['lat']?.toString() ?? '');
  final lng = double.tryParse(d['lng']?.toString() ?? '');
  if (lat == null || lng == null) {
    return jsonResponse(request, 422, {'ok': false, 'message': 'Lokasi GPS tidak tersedia.', 'result': 'Ditolak'});
  }
  final schoolLat = double.tryParse(await getSetting('school_lat')) ?? -7.2575;
  final schoolLng = double.tryParse(await getSetting('school_lng')) ?? 112.7521;
  final radius = double.tryParse(await getSetting('radius_m')) ?? 150;
  double distance;
  try {
    distance = LocationService.haversineMeters(lat, lng, schoolLat, schoolLng);
  } catch (_) {
    return jsonResponse(request, 422, {'ok': false, 'message': 'Koordinat tidak valid.', 'result': 'Ditolak'});
  }
  if (distance > radius) {
    return jsonResponse(request, 422, {'ok': false, 'message': 'Anda berada di luar area sekolah.', 'result': 'Ditolak', 'distance': distance.toStringAsFixed(1)});
  }
  final now = DateTime.now().toUtc().add(const Duration(hours: 7));
  final today = todayString();
  final existing = await store.one(
    'attendance',
    where: "student_id=? AND date=? AND status IN ('Hadir','Terlambat')",
    params: [student['id'], today],
  );
  if (existing != null) {
    return jsonResponse(request, 409, {'ok': false, 'message': 'Anda sudah melakukan absen hari ini.', 'result': 'Duplikat'});
  }
  final cutoff = await getSetting('cutoff');
  final parts = cutoff.split(':');
  final cutHour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 7 : 7;
  final cutMinute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  final cutoffDate = DateTime(now.year, now.month, now.day, cutHour, cutMinute);
  final status = now.isAfter(cutoffDate) ? 'Terlambat' : 'Hadir';
  await store.put('attendance', {
    'student_id': student['id'],
    'date': today,
    'time': '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}',
    'status': status,
    'lat': lat,
    'lng': lng,
    'distance': distance.toStringAsFixed(1),
    'device_id': d['device_id']?.toString(),
  });
  final notifyText = 'Absen $status: ${student['name']} pada $today pukul ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  for (final key in ['wali_phone', 'guruwali_phone']) {
    final phone = student[key]?.toString();
    if (phone != null && phone.isNotEmpty) {
      sendWhatsApp(phone, notifyText).catchError((_) {});
    }
  }
  jsonResponse(request, 200, {
    'ok': true,
    'message': 'Absen berhasil',
    'result': status,
    'status': status,
    'distance': distance,
  });
}

Future<void> history(HttpRequest request, Map<String, dynamic> d) async {
  final student = await studentByDevice(d['device_id']?.toString());
  if (student == null) return jsonResponse(request, 404, {'ok': false, 'message': 'Perangkat belum terdaftar'});
  final rows = await store.query(
    'attendance',
    where: 'student_id=?',
    params: [student['id']],
    orderBy: 'date DESC, time DESC',
  );
  jsonResponse(request, 200, {'ok': true, 'rows': rows});
}

Future<void> leaveAdd(HttpRequest request, Map<String, dynamic> d) async {
  final student = await studentByDevice(d['device_id']?.toString());
  if (student == null) return jsonResponse(request, 428, {'ok': false, 'message': 'Perangkat belum terdaftar'});
  final type = d['type']?.toString() ?? '';
  if (!['Izin', 'Sakit'].contains(type)) {
    return jsonResponse(request, 400, {'ok': false, 'message': 'Jenis izin tidak valid'});
  }
  await store.put('leaves', {
    'student_id': student['id'],
    'date': d['date']?.toString(),
    'type': type,
    'reason': d['reason']?.toString() ?? '',
    'status': 'Menunggu',
  });
  for (final key in ['wali_phone', 'guruwali_phone']) {
    final phone = student[key]?.toString();
    if (phone != null && phone.isNotEmpty) {
      sendWhatsApp(phone, '$type diajukan oleh ${student['name']} untuk ${d['date']}').catchError((_) {});
    }
  }
  jsonResponse(request, 200, {'ok': true, 'message': 'Pengajuan berhasil dikirim'});
}

Future<void> leaveMine(HttpRequest request, Map<String, dynamic> d) async {
  final student = await studentByDevice(d['device_id']?.toString());
  if (student == null) return jsonResponse(request, 428, {'ok': false, 'message': 'Perangkat belum terdaftar'});
  final rows = await store.query('leaves', where: 'student_id=?', params: [student['id']], orderBy: 'date DESC');
  jsonResponse(request, 200, {'ok': true, 'rows': rows});
}

Future<void> leaveList(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  final rows = await store.query('leaves', orderBy: 'date DESC');
  var visible = rows;
  if (u['role'] == 'guru') {
    final students = await store.query('students', where: 'jurusan=?', params: [u['jurusan']]);
    final ids = students.map((s) => s['id']).toSet();
    visible = rows.where((r) => ids.contains(r['student_id'])).toList();
  }
  final out = <Map<String, dynamic>>[];
  for (final r in visible) {
    final s = await store.get('students', r['student_id'] as String);
    out.add({...r, 'name': s?['name'], 'kelas': s?['kelas']});
  }
  jsonResponse(request, 200, {'ok': true, 'rows': out});
}

Future<void> leaveDecide(HttpRequest request, String id, Map<String, dynamic> d) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (!['guru', 'bk', 'admin'].contains(u['role'])) {
    return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  }
  final status = d['status']?.toString() ?? '';
  if (!['Disetujui', 'Ditolak'].contains(status)) {
    return jsonResponse(request, 400, {'ok': false, 'message': 'Status tidak valid'});
  }
  final updated = await store.update('leaves', id, {'status': status, 'decided_by': u['id']});
  if (updated == null) return jsonResponse(request, 404, {'ok': false, 'message': 'Tidak ditemukan'});
  jsonResponse(request, 200, {'ok': true});
}

Future<List<Map<String, dynamic>>> scopedStudents(Map<String, dynamic> u) async {
  if (u['role'] == 'guru') {
    return store.query('students', where: 'jurusan=?', params: [u['jurusan']]);
  }
  return store.query('students');
}

Future<void> rekap(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (!['guru', 'bk', 'admin'].contains(u['role'])) {
    return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  }
  final date = request.uri.queryParameters['date'] ?? todayString();
  final kelasFilter = request.uri.queryParameters['kelas'];
  final jurusanFilter = request.uri.queryParameters['jurusan'];
  final onlyLate = request.uri.queryParameters['terlambat'] == '1';
  var students = await scopedStudents(u);
  if (kelasFilter != null && kelasFilter.isNotEmpty) {
    students = students.where((s) => s['kelas'] == kelasFilter).toList();
  }
  if (jurusanFilter != null && jurusanFilter.isNotEmpty) {
    students = students.where((s) => s['jurusan'] == jurusanFilter).toList();
  }
  final rows = <Map<String, dynamic>>[];
  final summary = <String, int>{'Hadir': 0, 'Terlambat': 0, 'Izin': 0, 'Sakit': 0, 'Alpa': 0};
  for (final s in students) {
    var status = 'Alpa';
    var jam = '-';
    final att = await store.one(
      'attendance',
      where: 'student_id=? AND date=?',
      params: [s['id'], date],
    );
    if (att != null) {
      status = att['status']?.toString() ?? 'Hadir';
      jam = att['time']?.toString() ?? '-';
    } else {
      final leave = await store.one(
        'leaves',
        where: "student_id=? AND date=? AND status='Disetujui'",
        params: [s['id'], date],
      );
      if (leave != null) status = leave['type']?.toString() ?? 'Izin';
    }
    if (onlyLate && status != 'Terlambat') continue;
    summary[status] = (summary[status] ?? 0) + 1;
    rows.add({
      'nis': s['nis'] ?? '',
      'name': s['name'] ?? '',
      'kelas': s['kelas'] ?? '',
      'jurusan': s['jurusan'] ?? '',
      'status': status,
      'jam': jam,
    });
  }
  final scoped = await scopedStudents(u);
  jsonResponse(request, 200, {
    'ok': true,
    'date': date,
    'rows': rows,
    'summary': summary,
    'kelas': scoped.map((s) => s['kelas'].toString()).toSet().toList()..sort(),
    'jurusan': scoped.map((s) => s['jurusan'].toString()).toSet().toList()..sort(),
    'role': u['role'],
    'my_jurusan': u['jurusan'],
  });
}

Future<void> exportRekap(HttpRequest request, String path) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  final date = request.uri.queryParameters['date'] ?? todayString();
  var students = await scopedStudents(u);
  final kelasFilter = request.uri.queryParameters['kelas'];
  final jurusanFilter = request.uri.queryParameters['jurusan'];
  if (kelasFilter != null && kelasFilter.isNotEmpty) {
    students = students.where((s) => s['kelas'] == kelasFilter).toList();
  }
  if (jurusanFilter != null && jurusanFilter.isNotEmpty) {
    students = students.where((s) => s['jurusan'] == jurusanFilter).toList();
  }
  final rows = <List<String>>[];
  for (final s in students) {
    final att = await store.one('attendance', where: 'student_id=? AND date=?', params: [s['id'], date]);
    final status = att?['status'] ?? 'Alpa';
    final jam = att?['time'] ?? '-';
    rows.add([
      s['nis']?.toString() ?? '',
      s['name']?.toString() ?? '',
      s['kelas']?.toString() ?? '',
      s['jurusan']?.toString() ?? '',
      status.toString(),
      jam.toString(),
    ]);
  }
  final fmt = path.split('.').last;
  if (fmt == 'xlsx') {
    final workbook = excel_pkg.Excel.createExcel();
    final sheet = workbook['Rekap'];
    sheet.appendRow([
      excel_pkg.TextCellValue('NIS'),
      excel_pkg.TextCellValue('Nama'),
      excel_pkg.TextCellValue('Kelas'),
      excel_pkg.TextCellValue('Jurusan'),
      excel_pkg.TextCellValue('Status'),
      excel_pkg.TextCellValue('Jam'),
    ]);
    for (final row in rows) {
      sheet.appendRow(row.map(excel_pkg.TextCellValue.new).toList());
    }
    final bytes = workbook.save();
    if (bytes == null) return jsonResponse(request, 500, {'ok': false, 'message': 'Gagal membuat XLSX'});
    request.response.headers.contentType =
        ContentType.parse('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    request.response.headers.set('Content-Disposition', 'attachment; filename="rekap-$date.xlsx"');
    request.response.add(bytes);
    await request.response.close();
    return;
  }
  if (fmt == 'pdf') {
    final document = pw.Document();
    document.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (_) => [
        pw.Header(level: 0, child: pw.Text('Rekap Kehadiran $date')),
        pw.TableHelper.fromTextArray(
          headers: const ['NIS', 'Nama', 'Kelas', 'Jurusan', 'Status', 'Jam'],
          data: rows,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          cellAlignment: pw.Alignment.centerLeft,
        ),
      ],
    ));
    final bytes = await document.save();
    request.response.headers.contentType = ContentType.parse('application/pdf');
    request.response.headers.set('Content-Disposition', 'attachment; filename="rekap-$date.pdf"');
    request.response.add(bytes);
    await request.response.close();
    return;
  }
  final csv = StringBuffer('NIS,Nama,Kelas,Jurusan,Status,Jam\n');
  for (final row in rows) {
    csv.writeln(row.map((v) => '"${v.replaceAll('"', '""')}"').join(','));
  }
  request.response.headers.contentType = ContentType('text', 'csv', charset: 'utf-8');
  request.response.headers.set('Content-Disposition', 'attachment; filename="rekap-$date.csv"');
  request.response.add(utf8.encode(csv.toString()));
  await request.response.close();
}

Future<void> wali(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  final sid = u['student_id']?.toString();
  if (sid == null) return jsonResponse(request, 200, {'ok': true, 'rows': []});
  final student = await store.get('students', sid);
  final leaves = await store.query('leaves', where: 'student_id=?', params: [sid], orderBy: 'date DESC');
  jsonResponse(request, 200, {'ok': true, 'student': student, 'leaves': leaves});
}

Future<void> pengaturanGet(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (u['role'] != 'admin') return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  jsonResponse(request, 200, {
    'ok': true,
    'school_lat': await getSetting('school_lat'),
    'school_lng': await getSetting('school_lng'),
    'radius_m': await getSetting('radius_m'),
    'cutoff': await getSetting('cutoff'),
    'school_name': await getSetting('school_name'),
    'wa_provider': await getSetting('wa_provider'),
    'wa_url': await getSetting('wa_url'),
    'wa_token': await getSetting('wa_token'),
    'supabase_url': await getSetting('supabase_url'),
    'supabase_key': await getSetting('supabase_key'),
  });
}

Future<void> pengaturanPut(HttpRequest request, Map<String, dynamic> d) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (u['role'] != 'admin') return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  for (final key in [
    'school_lat',
    'school_lng',
    'radius_m',
    'cutoff',
    'school_name',
    'wa_provider',
    'wa_url',
    'wa_token',
    'supabase_url',
    'supabase_key',
  ]) {
    if (d.containsKey(key)) {
      await store.put('settings', {'id': key, 'value': d[key].toString()});
    }
  }
  jsonResponse(request, 200, {'ok': true});
}

Future<void> qr(HttpRequest request) async {
  final token = await getSetting('qr_token');
  request.response.headers.contentType = ContentType('image', 'svg+xml', charset: 'utf-8');
  request.response.write(QrCode.svg(token));
  await request.response.close();
}

Future<void> qrRegenerate(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (u['role'] != 'admin') return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  final token = 'SIHADIR-${CryptoUtils.sha256String('${DateTime.now().microsecondsSinceEpoch}').substring(0, 16)}';
  await store.put('settings', {'id': 'qr_token', 'value': token});
  jsonResponse(request, 200, {'ok': true, 'qr': token});
}

Future<void> dbStatus(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  final verify = await store.verify();
  final nodes = <String, dynamic>{};
  for (final entry in verify.entries) {
    nodes[entry.key] = {
      'status': entry.value.status,
      'rows': entry.value.rows,
      'bad_hashes': entry.value.badHashes,
    };
  }
  jsonResponse(request, 200, {
    'ok': true,
    'active': store.activeNode,
    'nodes': nodes,
    'events': store.events.map((e) => {'ts': e.ts, 'msg': e.msg}).toList(),
  });
}

Future<void> dbToggle(HttpRequest request, Map<String, dynamic> d) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  await store.setDown(d['node']?.toString() ?? '', d['down'] == true);
  jsonResponse(request, 200, {'ok': true});
}

Future<void> dbSync(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  final copied = await store.reconcile();
  jsonResponse(request, 200, {'ok': true, 'copied': copied});
}

Future<void> supabasePull(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (u['role'] != 'admin') return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  final url = await getSetting('supabase_url');
  final key = await getSetting('supabase_key');
  if (url.isEmpty || key.isEmpty) {
    return jsonResponse(request, 400, {'ok': false, 'message': 'Konfigurasi Supabase belum lengkap'});
  }
  final client = SupabaseRestClient(baseUrl: url, apiKey: key);
  try {
    final copied = await store.pullFromSupabase(client);
    jsonResponse(request, 200, {'ok': true, 'copied': copied});
  } catch (e) {
    jsonResponse(request, 502, {'ok': false, 'message': 'Sinkronisasi Supabase gagal: $e'});
  }
}

Future<void> logStatus(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  jsonResponse(request, 200, {
    'ok': true,
    'events': store.events.map((e) => {'ts': e.ts, 'msg': e.msg}).toList(),
  });
}

Future<void> processAlpa(HttpRequest request, Map<String, dynamic> d) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  final date = d['date']?.toString() ?? todayString();
  var processed = 0;
  for (final s in await store.query('students')) {
    final att = await store.one('attendance', where: 'student_id=? AND date=?', params: [s['id'], date]);
    final leave = await store.one(
      'leaves',
      where: "student_id=? AND date=? AND status='Disetujui'",
      params: [s['id'], date],
    );
    if (att == null && leave == null) {
      await store.put('attendance', {
        'student_id': s['id'],
        'date': date,
        'time': '-',
        'status': 'Alpa',
        'device_id': s['device_id'],
      });
      processed++;
    }
  }
  jsonResponse(request, 200, {'ok': true, 'processed': processed});
}

Future<void> checkInactive(HttpRequest request, Map<String, dynamic> d) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  final days = int.tryParse(d['days']?.toString() ?? '3') ?? 3;
  final cutoff = DateTime.now().subtract(Duration(days: days));
  var inactive = 0;
  for (final student in await store.query('students')) {
    final value = student['last_active_at']?.toString();
    DateTime? last;
    if (value != null && value.isNotEmpty) last = DateTime.tryParse(value)?.toLocal();
    if ((last == null || last.isBefore(cutoff)) && student['device_id']?.toString().isNotEmpty == true) {
      inactive++;
      await store.update('students', student['id'] as String, {'device_id': null});
    }
  }
  jsonResponse(request, 200, {'ok': true, 'inactive': inactive});
}

String? entityFromPath(String path) {
  final segments = Uri.parse(path).pathSegments;
  if (segments.length >= 3 && segments[0] == 'api' && segments[1] == 'admin') return segments[2];
  return null;
}

Future<void> adminList(HttpRequest request, String path) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  final ent = entityFromPath(path);
  if (!['users', 'students', 'kelas'].contains(ent)) {
    return jsonResponse(request, 404, {'ok': false, 'message': 'Data tidak ditemukan'});
  }
  final rows = await store.query(
    ent!,
    orderBy: ent == 'students' ? 'kelas, CAST(absen_no AS INTEGER)' : (ent == 'users' ? 'username' : 'name'),
  );
  for (final r in rows) {
    r.remove('pw_hash');
  }
  jsonResponse(request, 200, {'ok': true, 'rows': rows});
}

Future<void> adminAdd(HttpRequest request, String path, Map<String, dynamic> d) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (u['role'] != 'admin') return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  final ent = entityFromPath(path);
  if (!['users', 'students', 'kelas'].contains(ent)) {
    return jsonResponse(request, 404, {'ok': false, 'message': 'Data tidak ditemukan'});
  }
  final row = Map<String, dynamic>.from(d)..['active'] = d['active'] == false ? '0' : '1';
  if (ent == 'students') {
    if (row['nis']?.toString().isEmpty == true ||
        row['name']?.toString().isEmpty == true ||
        row['kelas']?.toString().isEmpty == true) {
      return jsonResponse(request, 400, {'ok': false, 'message': 'NIS, nama, dan kelas wajib diisi'});
    }
    if (await store.one('students', where: 'nis=?', params: [row['nis']]) != null) {
      return jsonResponse(request, 409, {'ok': false, 'message': 'NIS sudah ada'});
    }
  } else if (ent == 'kelas') {
    if (row['name']?.toString().isEmpty == true) {
      return jsonResponse(request, 400, {'ok': false, 'message': 'Nama kelas wajib diisi'});
    }
    if (await store.one('kelas', where: 'name=?', params: [row['name']]) != null) {
      return jsonResponse(request, 409, {'ok': false, 'message': 'Kelas sudah ada'});
    }
  }
  if (ent == 'users') {
    row['username'] = row['username']?.toString().toLowerCase();
    final password = row['password']?.toString() ?? '';
    if (row['username']?.toString().isEmpty == true ||
        !['admin', 'guru', 'bk', 'wali'].contains(row['role']) ||
        password.length < 6) {
      return jsonResponse(request, 400, {'ok': false, 'message': 'Username, peran, dan kata sandi valid wajib diisi'});
    }
    if (await store.one('users', where: 'username=?', params: [row['username']]) != null) {
      return jsonResponse(request, 409, {'ok': false, 'message': 'Username sudah dipakai'});
    }
    if (row['role'] == 'guru' && row['jurusan']?.toString().isEmpty == true) {
      return jsonResponse(request, 400, {'ok': false, 'message': 'Guru wajib memiliki jurusan'});
    }
    row['pw_hash'] = CryptoUtils.hashPassword(password);
  }
  row.remove('password');
  final id = await store.put(ent!, row);
  jsonResponse(request, 200, {'ok': true, 'id': id});
}

Future<void> adminEdit(HttpRequest request, String path, Map<String, dynamic> d) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (u['role'] != 'admin') return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  final segments = Uri.parse(path).pathSegments;
  if (segments.length < 4) return jsonResponse(request, 404, {'ok': false, 'message': 'Tidak ditemukan'});
  final ent = segments[2];
  final id = segments[3];
  final changes = Map<String, dynamic>.from(d);
  if (ent == 'users') {
    changes.remove('username');
  }
  if (d.containsKey('active')) changes['active'] = d['active'] == true ? '1' : '0';
  if (d['reset_device'] == true) changes['device_id'] = null;
  if (d['password']?.toString().isNotEmpty == true) {
    changes['pw_hash'] = CryptoUtils.hashPassword(d['password'].toString());
  }
  changes.remove('password');
  changes.remove('reset_device');
  final updated = await store.update(ent, id, changes);
  if (updated == null) return jsonResponse(request, 404, {'ok': false, 'message': 'Tidak ditemukan'});
  jsonResponse(request, 200, {'ok': true});
}

Future<void> adminDelete(HttpRequest request, String path) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (u['role'] != 'admin') return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  final segments = Uri.parse(path).pathSegments;
  if (segments.length < 4) return jsonResponse(request, 404, {'ok': false, 'message': 'Tidak ditemukan'});
  if (segments[2] == 'users' && segments[3] == u['id']) {
    return jsonResponse(request, 400, {'ok': false, 'message': 'Tidak dapat menghapus akun sendiri'});
  }
  await store.delete(segments[2], segments[3]);
  jsonResponse(request, 200, {'ok': true});
}

int findBytes(List<int> source, List<int> needle, [int start = 0]) {
  if (needle.isEmpty) return -1;
  for (var i = start; i <= source.length - needle.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (source[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}

Future<void> importStudents(HttpRequest request) async {
  final u = await currentUser(request);
  if (u == null) return jsonResponse(request, 401, {'ok': false, 'message': 'Silakan login'});
  if (u['role'] != 'admin') return jsonResponse(request, 403, {'ok': false, 'message': 'Akses ditolak'});
  final contentType = request.headers.contentType;
  final boundary = contentType?.parameters['boundary'];
  if (boundary == null) return jsonResponse(request, 400, {'ok': false, 'message': 'Upload multipart diperlukan'});
  final bytes = await request.fold<List<int>>(<int>[], (previous, chunk) => previous..addAll(chunk));
  final boundaryBytes = utf8.encode('--$boundary');
  final marker = findBytes(bytes, boundaryBytes);
  var contentStart = marker >= 0 ? marker : 0;
  while (contentStart < bytes.length) {
    final crlf = bytes.indexOf(13, contentStart);
    if (crlf < 0) break;
    if (crlf + 3 < bytes.length &&
        bytes[crlf] == 13 &&
        bytes[crlf + 1] == 10 &&
        bytes[crlf + 2] == 13 &&
        bytes[crlf + 3] == 10) {
      contentStart = crlf + 4;
      break;
    }
    contentStart = crlf + 1;
  }
  final endMarker = findBytes(bytes, utf8.encode('--$boundary--'), contentStart);
  var end = endMarker >= 0 ? endMarker : bytes.length;
  if (end >= 2 && bytes[end - 2] == 13 && bytes[end - 1] == 10) end -= 2;
  final fileBytes = bytes.sublist(contentStart, end);
  var rows = <List<String>>[];
  final filenameHeader = utf8.decode(bytes.sublist(0, marker >= 0 ? marker : 0), allowMalformed: true).toLowerCase();
  if (filenameHeader.contains('.xlsx')) {
    final decoded = excel_pkg.Excel.decodeBytes(fileBytes);
    final table = decoded.tables.values.first;
    for (final row in table.rows) {
      rows.add(row.map((cell) => cell?.value?.toString() ?? '').toList());
    }
  } else {
    final text = utf8.decode(fileBytes, allowMalformed: true).replaceFirst('\ufeff', '');
    for (final line in const LineSplitter().convert(text)) {
      if (line.trim().isNotEmpty) {
        rows.add(line.split(',').map((v) => v.trim().replaceAll(RegExp(r'^"|"$'), '')).toList());
      }
    }
  }
  if (rows.isNotEmpty &&
      rows.first.isNotEmpty &&
      rows.first.first.toLowerCase().startsWith('nis')) {
    rows = rows.sublist(1);
  }
  var imported = 0;
  for (final row in rows) {
    if (row.length < 4) continue;
    final nis = row[0].trim();
    final name = row[1].trim();
    final kelas = row[2].trim();
    final jurusan = row[3].trim();
    if (nis.isEmpty || name.isEmpty || kelas.isEmpty) continue;
    if (await store.one('students', where: 'nis=?', params: [nis]) != null) continue;
    await store.put('students', {
      'nis': nis,
      'name': name,
      'kelas': kelas,
      'jurusan': jurusan,
      'absen_no': row.length > 4 ? row[4].trim() : '',
      'wali_name': row.length > 5 ? row[5].trim() : '',
      'wali_phone': row.length > 6 ? row[6].trim() : '',
      'guruwali_name': row.length > 7 ? row[7].trim() : '',
      'guruwali_phone': row.length > 8 ? row[8].trim() : '',
      'active': '1',
    });
    imported++;
  }
  jsonResponse(request, 200, {'ok': true, 'imported': imported});
}

Future<void> serveStatic(HttpRequest request, String path) async {
  final webDir = p.join(Directory.current.path, 'flutter_app', 'build', 'web');
  var relative = path == '/' ? 'index.html' : path.substring(1);
  if (relative.contains('..')) relative = 'index.html';
  var file = File(p.join(webDir, relative));
  if (!await file.exists()) file = File(p.join(webDir, 'index.html'));
  if (!await file.exists()) {
    return jsonResponse(request, 404, {'ok': false, 'message': 'Flutter build/web belum ditemukan'});
  }
  final ext = p.extension(file.path).toLowerCase();
  const types = {
    '.html': 'text/html',
    '.js': 'application/javascript',
    '.css': 'text/css',
    '.json': 'application/json',
    '.png': 'image/png',
    '.jpg': 'image/jpeg',
    '.svg': 'image/svg+xml',
    '.ico': 'image/x-icon',
    '.woff': 'font/woff',
    '.woff2': 'font/woff2',
  };
  request.response.headers.contentType = ContentType.parse(types[ext] ?? 'application/octet-stream');
  request.response.add(await file.readAsBytes());
  await request.response.close();
}

void jsonResponse(HttpRequest request, int status, Map<String, dynamic> body) {
  request.response.statusCode = status;
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(body));
  request.response.close();
}
