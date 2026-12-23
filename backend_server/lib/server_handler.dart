import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'location_service.dart';
import 'multi_node_store.dart';
import 'qr_code.dart';
import 'sihadir_service.dart';

class SihadirHttpHandler {
  final SihadirService service;
  SihadirHttpHandler(this.service);

  void _setHeaders(HttpResponse res) {
    res.headers.set('Access-Control-Allow-Origin', '*');
    res.headers.set('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
    res.headers.set('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.headers.set('X-Content-Type-Options', 'nosniff');
    res.headers.set('X-Frame-Options', 'DENY');
    res.headers.set('Referrer-Policy', 'strict-origin-when-cross-origin');
    res.headers.set('Permissions-Policy', 'geolocation=(self), camera=(self)');
  }

  Future<void> _json(HttpResponse res, int status, Map<String, dynamic> body) async {
    _setHeaders(res);
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }

  Future<void> _bytes(
    HttpResponse res,
    int status,
    Uint8List data,
    String mime,
    String filename,
  ) async {
    _setHeaders(res);
    res.statusCode = status;
    res.headers.contentType = ContentType.parse(mime);
    res.headers.set('Content-Disposition', 'attachment; filename=$filename');
    res.add(data);
    await res.close();
  }

  Future<Map<String, dynamic>> _readJson(HttpRequest req) async {
    final raw = await utf8.decoder.bind(req).join();
    if (raw.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, dynamic>?> _requireAuth(
    HttpRequest req,
    HttpResponse res, [
    List<String> roles = const [],
  ]) async {
    final u = await service.authenticateBearer(req.headers.value('authorization'));
    if (u == null) {
      await _json(res, 401, {'ok': false, 'message': 'Silakan login'});
      return null;
    }
    if (roles.isNotEmpty && !roles.contains(u['role'])) {
      await _json(res, 403, {'ok': false, 'message': 'Akses ditolak untuk peran Anda'});
      return null;
    }
    return u;
  }

  Future<void> handle(HttpRequest req) async {
    final res = req.response;
    if (req.method == 'OPTIONS') {
      _setHeaders(res);
      res.statusCode = 204;
      await res.close();
      return;
    }

    final path = req.uri.path;
    final method = req.method;

    try {
      // ---------- Health & Public Config ----------
      if (method == 'GET' && path == '/api/config') {
        return await _json(res, 200, {
          'ok': true,
          'school': await service.getSetting('school_name'),
          'cutoff': await service.getSetting('cutoff'),
          'school_lat': await service.getSetting('school_lat'),
          'school_lng': await service.getSetting('school_lng'),
          'radius_m': await service.getSetting('radius_m'),
        });
      }
      if (method == 'GET' && path == '/api/public/kelas') {
        return await _json(res, 200, {'ok': true, 'kelas': await service.getPublicKelas()});
      }
      if (method == 'GET' && path == '/api/public/siswa') {
        final kelas = req.uri.queryParameters['kelas'] ?? '';
        final rows = await service.getUnregisteredStudents(kelas);
        return await _json(res, 200, {
          'ok': true,
          'siswa': rows
              .map((r) => {'id': r['id'], 'name': r['name'], 'absen_no': r['absen_no']})
              .toList(),
        });
      }
      if (method == 'GET' && path == '/qr.svg') {
        final token = await service.ensureQrToken();
        res.headers.contentType = ContentType('image', 'svg+xml', charset: 'utf-8');
        res.write(QrCode.svg(token));
        await res.close();
        return;
      }

      // ---------- Auth ----------
      if (method == 'POST' && path == '/api/login') {
        final d = await _readJson(req);
        final r = await service.login(
          d['username']?.toString() ?? '',
          d['password']?.toString() ?? '',
        );
        return await _json(res, r.ok ? 200 : 401, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path == '/api/reset/request') {
        final d = await _readJson(req);
        final r = await service.resetRequest(d['username']?.toString() ?? '');
        return await _json(res, r.ok ? 200 : 429, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path == '/api/reset/confirm') {
        final d = await _readJson(req);
        final r = await service.resetConfirm(
          username: d['username']?.toString() ?? '',
          code: d['code']?.toString() ?? '',
          newPassword: d['new_password']?.toString() ?? '',
        );
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'GET' && path == '/api/me') {
        final u = await _requireAuth(req, res);
        if (u == null) return;
        return await _json(res, 200, {
          'ok': true,
          'user': {
            'id': u['id'],
            'username': u['username'],
            'name': u['name'],
            'role': u['role'],
            'jurusan': u['jurusan'],
          },
        });
      }
      if (method == 'POST' && path == '/api/logout') {
        await service.logout();
        return await _json(res, 200, {'ok': true, 'message': 'Berhasil keluar'});
      }

      // ---------- Student Device & Attendance ----------
      if (method == 'POST' && path == '/api/device/status') {
        final d = await _readJson(req);
        final s = await service.studentByDevice(d['device_id']?.toString() ?? '');
        if (s == null) return await _json(res, 200, {'ok': true, 'registered': false});
        return await _json(res, 200, {
          'ok': true,
          'registered': true,
          'student': {'name': s['name'], 'kelas': s['kelas'], 'absen_no': s['absen_no']},
        });
      }
      if (method == 'POST' && path == '/api/device/register') {
        final d = await _readJson(req);
        final r = await service.registerDevice(
          d['device_id']?.toString() ?? '',
          d['student_id']?.toString() ?? '',
        );
        return await _json(res, r.ok ? 200 : 409, {'ok': r.ok, 'message': r.message, 'student': r.data});
      }
      if (method == 'POST' && path == '/api/absen') {
        final d = await _readJson(req);
        final lat = double.tryParse(d['lat']?.toString() ?? '');
        final lng = double.tryParse(d['lng']?.toString() ?? '');
        final acc = double.tryParse(d['accuracy']?.toString() ?? '') ?? 10.0;
        final isMock = d['mock'] == true;
        final geo = (lat != null && lng != null)
            ? GeoFix(lat: lat, lng: lng, accuracy: acc, isMock: isMock)
            : null;
        final r = await service.submitAbsen(
          deviceId: d['device_id']?.toString() ?? '',
          qr: d['qr']?.toString() ?? '',
          geo: geo,
        );
        return await _json(res, r.ok ? 200 : 422, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path == '/api/riwayat') {
        final d = await _readJson(req);
        final rows = await service.getMyHistory(d['device_id']?.toString() ?? '');
        return await _json(res, 200, {'ok': true, 'riwayat': rows});
      }
      if (method == 'POST' && path == '/api/device/summary') {
        final d = await _readJson(req);
        final summ = await service.getStudentSummary(d['device_id']?.toString() ?? '');
        return await _json(res, 200, summ);
      }

      // ---------- Leaves (Izin / Sakit) ----------
      if (method == 'POST' && path == '/api/izin/ajukan') {
        final d = await _readJson(req);
        final r = await service.submitLeave(
          deviceId: d['device_id']?.toString() ?? '',
          type: d['type']?.toString() ?? '',
          date: d['date']?.toString() ?? '',
          reason: d['reason']?.toString() ?? '',
        );
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'POST' && path == '/api/izin/saya') {
        final d = await _readJson(req);
        final rows = await service.getMyLeaves(d['device_id']?.toString() ?? '');
        return await _json(res, 200, {'ok': true, 'izin': rows});
      }
      if (method == 'GET' && path == '/api/izin') {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        return await _json(res, 200, {'ok': true, 'izin': await service.listLeavesForUser(u)});
      }
      if (method == 'POST' && path == '/api/izin/staff') {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final r = await service.submitLeaveByStaff(
          user: u,
          studentId: d['student_id']?.toString() ?? '',
          type: d['type']?.toString() ?? '',
          date: d['date']?.toString() ?? '',
          reason: d['reason']?.toString() ?? '',
          autoApprove: d['auto_approve'] != false,
        );
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'PUT' && path.startsWith('/api/izin/')) {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        final id = path.substring('/api/izin/'.length);
        final d = await _readJson(req);
        final r = await service.decideLeave(u, id, d['status']?.toString() ?? '');
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }

      // ---------- Rekap & Export ----------
      if (method == 'GET' && path == '/api/rekap') {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        final qp = req.uri.queryParameters;
        final n = service.now();
        final date = qp['date'] ??
            '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
        final rekap = await service.buildRekap(
          u,
          date,
          kelas: qp['kelas'],
          jurusan: qp['jurusan'],
          onlyLate: qp['terlambat'] == '1',
        );
        final scoped = await service.scopeStudents(u);
        final ks = scoped.map((s) => s['kelas'].toString()).toSet().toList()..sort();
        final js = scoped.map((s) => s['jurusan'].toString()).toSet().toList()..sort();
        return await _json(res, 200, {
          'ok': true,
          'date': date,
          'rows': rekap.rows,
          'summary': rekap.summary,
          'kelas': ks,
          'jurusan': js,
          'role': u['role'],
          'my_jurusan': u['jurusan'],
        });
      }
      if (method == 'GET' && path == '/api/rekap/bulanan') {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        final qp = req.uri.queryParameters;
        final n = service.now();
        final month = qp['month'] ??
            '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}';
        final rows = await service.buildMonthlyRekap(
          u,
          month,
          kelas: qp['kelas'],
          jurusan: qp['jurusan'],
        );
        return await _json(res, 200, {'ok': true, 'month': month, 'rows': rows});
      }
      if (method == 'GET' && (path == '/export/rekap.pdf' || path == '/export/rekap.xlsx')) {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        final qp = req.uri.queryParameters;
        final n = service.now();
        final date = qp['date'] ??
            '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
        final rekap = await service.buildRekap(
          u,
          date,
          kelas: qp['kelas'],
          jurusan: qp['jurusan'],
        );
        final school = await service.getSetting('school_name');
        if (path.endsWith('.pdf')) {
          final bytes = await service.exportRekapPdf(
            schoolName: school,
            date: date,
            rows: rekap.rows,
            summary: rekap.summary,
          );
          return await _bytes(res, 200, bytes, 'application/pdf', 'rekap-$date.pdf');
        } else {
          final bytes = service.exportRekapExcel(
            schoolName: school,
            date: date,
            rows: rekap.rows,
          );
          return await _bytes(
            res,
            200,
            bytes,
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'rekap-$date.xlsx',
          );
        }
      }

      // ---------- Admin & BK ----------
      if (method == 'POST' && path == '/api/admin/alpa') {
        final u = await _requireAuth(req, res, ['admin', 'bk']);
        if (u == null) return;
        final d = await _readJson(req);
        final n = service.now();
        final date = d['date']?.toString() ??
            '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
        final count = await service.prosesAlpa(u, date);
        return await _json(res, 200, {'ok': true, 'alpa': count});
      }
      if (method == 'GET' && path == '/api/admin/log') {
        final u = await _requireAuth(req, res, ['admin', 'bk']);
        if (u == null) return;
        final logs = await service.getLogs();
        return await _json(res, 200, {
          'ok': true,
          'rejections': logs.rejections,
          'notifs': logs.notifs,
        });
      }

      // ---------- Admin Settings, QR, DB, Supabase ----------
      if (method == 'GET' && path == '/api/admin/pengaturan') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        return await _json(res, 200, {
          'ok': true,
          'school_name': await service.getSetting('school_name'),
          'school_lat': await service.getSetting('school_lat'),
          'school_lng': await service.getSetting('school_lng'),
          'radius_m': await service.getSetting('radius_m'),
          'cutoff': await service.getSetting('cutoff'),
          'checkout_time': await service.getSetting('checkout_time'),
          'workdays': await service.getSetting('workdays'),
          'wa_provider': await service.getSetting('wa_provider'),
          'wa_gateway_url': await service.getSetting('wa_gateway_url'),
          'wa_gateway_token': await service.getSetting('wa_gateway_token'),
          'supabase_url': await service.getSetting('supabase_url'),
          'supabase_key': await service.getSetting('supabase_key'),
          'qr_token': await service.ensureQrToken(),
        });
      }
      if (method == 'PUT' && path == '/api/admin/pengaturan') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final r = await service.updateSchoolSettings(
          schoolName: d['school_name']?.toString() ?? '',
          latStr: d['school_lat']?.toString() ?? '',
          lngStr: d['school_lng']?.toString() ?? '',
          radiusStr: d['radius_m']?.toString() ?? '',
          cutoff: d['cutoff']?.toString() ?? '',
          checkoutTime: d['checkout_time']?.toString(),
          workdays: d['workdays']?.toString(),
          waProvider: d['wa_provider']?.toString(),
          waGatewayUrl: d['wa_gateway_url']?.toString(),
          waGatewayToken: d['wa_gateway_token']?.toString(),
          supabaseUrl: d['supabase_url']?.toString(),
          supabaseKey: d['supabase_key']?.toString(),
          actor: u,
        );
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'GET' && path == '/api/admin/qr') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        return await _json(res, 200, {'ok': true, 'qr_token': await service.ensureQrToken()});
      }
      if (method == 'POST' && path == '/api/admin/qr/regenerate') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final tok = await service.regenerateQrToken();
        return await _json(res, 200, {'ok': true, 'qr_token': tok});
      }
      if (method == 'GET' && path == '/api/admin/db') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final verify = await service.store.verify();
        return await _json(res, 200, {
          'ok': true,
          'active': service.store.activeNode,
          'nodes': kStoreNodes
              .map((n) => {'name': n, 'alive': service.store.isAlive(n)})
              .toList(),
          'verify': verify.map((k, v) => MapEntry(k, {
                'status': v.status,
                'baris': v.rows,
                'hash_salah': v.badHashes,
              })),
          'events': service.store.events.reversed
              .take(20)
              .map((e) => {'ts': e.ts, 'msg': e.msg})
              .toList(),
        });
      }
      if (method == 'POST' && path == '/api/admin/db/toggle') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final node = d['node']?.toString() ?? '';
        if (!kStoreNodes.contains(node)) {
          return await _json(res, 400, {'ok': false, 'message': 'Node tidak dikenal'});
        }
        await service.store.setDown(node, d['down'] == true);
        return await _json(res, 200, {'ok': true, 'active': service.store.activeNode});
      }
      if (method == 'POST' && path == '/api/admin/db/sync') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        return await _json(res, 200, {'ok': true, 'copied': await service.store.reconcile()});
      }
      if (method == 'POST' && path == '/api/admin/supabase/push') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final r = await service.pushToSupabase(actor: u);
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path == '/api/admin/supabase/pull') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final r = await service.pullFromSupabase(actor: u);
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'GET' && path == '/api/admin/backup') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final data = await service.exportBackup(u);
        return await _json(res, 200, {'ok': true, ...data});
      }
      if (method == 'POST' && path == '/api/admin/restore') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final count = await service.importBackup(u, d);
        return await _json(res, 200, {'ok': true, 'restored': count});
      }

      // ---------- Holidays & Teacher Attendance ----------
      if (method == 'GET' && path == '/api/admin/holidays') {
        final u = await _requireAuth(req, res, ['admin', 'guru', 'bk']);
        if (u == null) return;
        return await _json(res, 200, {'ok': true, 'holidays': await service.listHolidays()});
      }
      if (method == 'POST' && path == '/api/admin/holidays') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final r = await service.addHoliday(
          d['date']?.toString() ?? '',
          d['name']?.toString() ?? '',
          actor: u,
        );
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'DELETE' && path.startsWith('/api/admin/holidays/')) {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final id = path.substring('/api/admin/holidays/'.length);
        final r = await service.deleteHoliday(id, actor: u);
        return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }

      // ---------- Master CRUD ----------
      if (method == 'POST' && path == '/api/admin/import') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final raw = await req.fold<List<int>>(<int>[], (previous, chunk) => previous..addAll(chunk));
        final contentType = req.headers.contentType;
        final boundary = contentType?.parameters['boundary'];
        if (boundary != null) {
          // Flutter mobile_siswa / flutter_app mengunggah sebagai multipart/form-data (field 'file').
          final file = _parseMultipartFile(raw, boundary);
          if (file == null) {
            return await _json(res, 400, {'ok': false, 'message': 'Gagal membaca file unggahan'});
          }
          final out = file.filename.endsWith('.xlsx')
              ? await service.importStudentsExcel(file.bytes)
              : await service.importStudentsCsv(utf8.decode(file.bytes));
          return await _json(res, 200, {'ok': true, 'added': out.added, 'skipped': out.skipped});
        }
        // Web dashboard mengirim JSON dengan content_base64.
        final d = _decodeJson(raw);
        final filename = (d['filename']?.toString() ?? '').toLowerCase();
        final b64 = d['content_base64']?.toString() ?? '';
        if (b64.isEmpty) return await _json(res, 400, {'ok': false, 'message': 'File kosong'});
        final fileBytes = base64Decode(b64);
        final out = filename.endsWith('.xlsx')
            ? await service.importStudentsExcel(fileBytes)
            : await service.importStudentsCsv(utf8.decode(fileBytes));
        return await _json(res, 200, {'ok': true, 'added': out.added, 'skipped': out.skipped});
      }

      final adminEntMatch = RegExp(r'^/api/admin/(students|kelas|users)(?:/([^/]+))?$').firstMatch(path);
      if (adminEntMatch != null) {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final ent = adminEntMatch.group(1)!;
        final id = adminEntMatch.group(2);
        if (method == 'GET' && id == null) {
          return await _json(res, 200, {'ok': true, 'rows': await service.listEntity(ent, actor: u)});
        }
        if (method == 'POST' && id == null) {
          final d = await _readJson(req);
          final r = await service.addEntity(ent, d, actor: u);
          return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
        }
        if (method == 'PUT' && id != null) {
          final d = await _readJson(req);
          final r = await service.editEntity(ent, id, d, actor: u);
          return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
        }
        if (method == 'DELETE' && id != null) {
          final r = await service.deleteEntity(ent, id, currentUserId: u['id']?.toString(), actor: u);
          return await _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
        }
      }

      // ---------- Wali ----------
      if (method == 'GET' && path == '/api/wali') {
        final u = await _requireAuth(req, res, ['wali']);
        if (u == null) return;
        final r = await service.getWaliData(u);
        return await _json(res, r.ok ? 200 : 404, {'ok': r.ok, 'message': r.message, ...r.data});
      }

      return await _json(res, 404, {'ok': false, 'message': 'Endpoint tidak ditemukan'});
    } catch (e) {
      return _json(res, 500, {'ok': false, 'message': 'Server error: $e'});
    }
  }
}

/// Ekstrak berkas unggulan pertama dari body multipart/form-data
/// (dikirim oleh aplikasi Flutter melalui http.MultipartRequest).
({String filename, Uint8List bytes})? _parseMultipartFile(
  List<int> body,
  String boundary,
) {
  final boundaryBytes = utf8.encode('--$boundary');
  final marker = findBytes(body, boundaryBytes);
  if (marker < 0) return null;

  final headerEnd = findBytes(body, const [13, 10, 13, 10], marker);
  String filename = 'upload';
  if (headerEnd > 0) {
    final headerText = utf8.decode(body.sublist(marker, headerEnd), allowMalformed: true);
    final m = RegExp(r'filename="([^"]*)"').firstMatch(headerText);
    if (m != null && m.group(1)!.isNotEmpty) filename = m.group(1)!;
  }

  var contentStart = headerEnd >= 0 ? headerEnd + 4 : marker + boundaryBytes.length;
  final endMarker = findBytes(body, utf8.encode('--$boundary--'), contentStart);
  var end = endMarker >= 0 ? endMarker : body.length;
  if (end >= 2 && body[end - 2] == 13 && body[end - 1] == 10) end -= 2;
  if (end <= contentStart) return null;
  return (filename: filename.toLowerCase(), bytes: Uint8List.fromList(body.sublist(contentStart, end)));
}

/// Decode body JSON (digunakan oleh web dashboard: content_base64).
/// Kembalikan {} jika body kosong atau bukan JSON.
Map<String, dynamic> _decodeJson(List<int> raw) {
  final text = utf8.decode(raw, allowMalformed: true);
  if (text.trim().isEmpty) return {};
  try {
    final decoded = jsonDecode(text);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
  } catch (_) {
    return {};
  }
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
