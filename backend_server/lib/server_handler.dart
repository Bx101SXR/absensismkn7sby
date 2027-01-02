import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'location_service.dart';
import 'multi_node_store.dart';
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
      if (method == 'GET' && (path == '/' || path == '/health')) {
        return _json(res, 200, {'ok': true, 'service': 'SIHADIR Backend', 'active_node': service.store.activeNode});
      }
      if (method == 'GET' && path == '/api/config') {
        return _json(res, 200, {
          'ok': true,
          'school': await service.getSetting('school_name'),
          'cutoff': await service.getSetting('cutoff'),
          'school_lat': await service.getSetting('school_lat'),
          'school_lng': await service.getSetting('school_lng'),
          'radius_m': await service.getSetting('radius_m'),
        });
      }
      if (method == 'GET' && path == '/api/public/kelas') {
        return _json(res, 200, {'ok': true, 'kelas': await service.getPublicKelas()});
      }
      if (method == 'GET' && path == '/api/public/siswa') {
        final kelas = req.uri.queryParameters['kelas'] ?? '';
        final rows = await service.getUnregisteredStudents(kelas);
        // H2: JANGAN bocorkan id internal maupun NIS siswa di endpoint publik.
        // Cukup nama + nomor absen untuk ditampilkan di daftar pilihan.
        return _json(res, 200, {
          'ok': true,
          'siswa': rows
              .map((r) => {'name': r['name'], 'absen_no': r['absen_no']})
              .toList(),
        });
      }

      // ---------- Auth ----------
      if (method == 'POST' && path == '/api/login') {
        final d = await _readJson(req);
        final r = await service.login(
          d['username']?.toString() ?? '',
          d['password']?.toString() ?? '',
        );
        return _json(res, r.ok ? 200 : 401, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path == '/api/reset/request') {
        final d = await _readJson(req);
        final r = await service.resetRequest(d['username']?.toString() ?? '');
        return _json(res, r.ok ? 200 : 429, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path == '/api/reset/confirm') {
        final d = await _readJson(req);
        final r = await service.resetConfirm(
          username: d['username']?.toString() ?? '',
          code: d['code']?.toString() ?? '',
          newPassword: d['new_password']?.toString() ?? '',
        );
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'GET' && path == '/api/me') {
        final u = await _requireAuth(req, res);
        if (u == null) return;
        return _json(res, 200, {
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

      // ---------- Student Device & Attendance ----------
      if (method == 'POST' && path == '/api/device/status') {
        final d = await _readJson(req);
        final s = await service.studentByDevice(d['device_id']?.toString() ?? '');
        if (s == null) return _json(res, 200, {'ok': true, 'registered': false});
        return _json(res, 200, {
          'ok': true,
          'registered': true,
          'student': {'name': s['name'], 'kelas': s['kelas'], 'absen_no': s['absen_no']},
        });
      }
      if (method == 'POST' && path == '/api/device/register') {
        final d = await _readJson(req);
        final r = await service.registerDevice(
          deviceId: d['device_id']?.toString() ?? '',
          kelas: d['kelas']?.toString() ?? '',
          absenNo: d['absen_no']?.toString() ?? '',
          nis: d['nis']?.toString() ?? '',
        );
        return _json(res, r.ok ? 200 : 409, {'ok': r.ok, 'message': r.message, 'student': r.data});
      }
      if (method == 'POST' && path == '/api/student/login') {
        final d = await _readJson(req);
        final r = await service.studentLogin(
          deviceId: d['device_id']?.toString() ?? '',
          nisn: d['nisn']?.toString() ?? '',
          password: d['password']?.toString() ?? '',
        );
        return _json(res, r.ok ? 200 : 401, {'ok': r.ok, 'message': r.message, 'student': r.data});
      }
      if (method == 'POST' && path == '/api/student/password') {
        final d = await _readJson(req);
        final r = await service.studentChangePassword(
          deviceId: d['device_id']?.toString() ?? '',
          oldPassword: d['old_password']?.toString() ?? '',
          newPassword: d['new_password']?.toString() ?? '',
        );
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'POST' && path == '/api/absen') {
        final d = await _readJson(req);
        final lat = double.tryParse(d['lat']?.toString() ?? '');
        final lng = double.tryParse(d['lng']?.toString() ?? '');
        final acc = double.tryParse(d['accuracy']?.toString() ?? '') ?? 10.0;
        final isMock = d['mock'] == true;
        final rootDetected = d['root_detected'] == true;
        final mockLocation = d['mock_location'] == true;
        final locationInjected = d['location_injected'] == true;
        final geo = (lat != null && lng != null)
            ? GeoFix(lat: lat, lng: lng, accuracy: acc, isMock: isMock)
            : null;
        final r = await service.submitAbsen(
          deviceId: d['device_id']?.toString() ?? '',
          qr: d['qr']?.toString() ?? '',
          geo: geo,
          rootDetected: rootDetected,
          mockLocationFlag: mockLocation,
          locationInjectedFlag: locationInjected,
        );
        return _json(res, r.ok ? 200 : 422, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path == '/api/riwayat') {
        final d = await _readJson(req);
        final rows = await service.getMyHistory(d['device_id']?.toString() ?? '');
        return _json(res, 200, {'ok': true, 'riwayat': rows});
      }
      if (method == 'POST' && path == '/api/device/summary') {
        final d = await _readJson(req);
        final summ = await service.getStudentSummary(d['device_id']?.toString() ?? '');
        return _json(res, 200, summ);
      }

      // ---------- Leaves (Izin / Sakit) ----------
      if (method == 'POST' && path == '/api/izin/ajukan') {
        final d = await _readJson(req);
        final r = await service.submitLeave(
          deviceId: d['device_id']?.toString() ?? '',
          type: d['type']?.toString() ?? '',
          date: d['date']?.toString() ?? '',
          reason: d['reason']?.toString() ?? '',
          imageB64: d['image_b64']?.toString(),
        );
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'POST' && path == '/api/izin/saya') {
        final d = await _readJson(req);
        final rows = await service.getMyLeaves(d['device_id']?.toString() ?? '');
        return _json(res, 200, {'ok': true, 'izin': rows});
      }
      if (method == 'GET' && path == '/api/izin') {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        return _json(res, 200, {'ok': true, 'izin': await service.listLeavesForUser(u)});
      }
      if (method == 'GET' && path.startsWith('/api/izin/') && path.endsWith('/surat')) {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        final id = path.substring('/api/izin/'.length, path.length - '/surat'.length);
        final att = await service.getLeaveAttachment(u, id);
        if (att == null) {
          return _json(res, 404, {'ok': false, 'message': 'Surat tidak ditemukan'});
        }
        return _bytes(res, 200, att.bytes, att.mime, 'surat-$id.jpg');
      }
      if (method == 'POST' && path == '/api/izin/purge') {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        final n = await service.purgeDecidedLeaves(u);
        return _json(res, 200, {
          'ok': true,
          'removed': n,
          'message': 'Menghapus $n riwayat yang sudah diputuskan.',
        });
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
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'PUT' && path.startsWith('/api/izin/')) {
        final u = await _requireAuth(req, res, ['guru', 'bk', 'admin']);
        if (u == null) return;
        final id = path.substring('/api/izin/'.length);
        final d = await _readJson(req);
        final r = await service.decideLeave(u, id, d['status']?.toString() ?? '');
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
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
        return _json(res, 200, {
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
        return _json(res, 200, {'ok': true, 'month': month, 'rows': rows});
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
          return _bytes(res, 200, bytes, 'application/pdf', 'rekap-$date.pdf');
        } else {
          final bytes = service.exportRekapExcel(
            schoolName: school,
            date: date,
            rows: rekap.rows,
          );
          return _bytes(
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
        return _json(res, 200, {'ok': true, 'alpa': count});
      }
      if (method == 'GET' && path == '/api/admin/log') {
        final u = await _requireAuth(req, res, ['admin', 'bk']);
        if (u == null) return;
        final logs = await service.getLogs();
        return _json(res, 200, {
          'ok': true,
          'rejections': logs.rejections,
          'notifs': logs.notifs,
        });
      }

      // ---------- Admin Settings, QR, DB, Supabase ----------
      if (method == 'GET' && path == '/api/admin/pengaturan') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        return _json(res, 200, {
          'ok': true,
          'school_name': await service.getSetting('school_name'),
          'school_lat': await service.getSetting('school_lat'),
          'school_lng': await service.getSetting('school_lng'),
          'radius_m': await service.getSetting('radius_m'),
          'cutoff': await service.getSetting('cutoff'),
          'checkout_time': await service.getSetting('checkout_time'),
          'workdays': await service.getSetting('workdays'),
          'wa_provider': await service.getSetting('wa_provider'),
          'wa_session_id': await service.getSetting('wa_session_id'),
          'wa_session_name': await service.getSetting('wa_session_name'),
          'wa_convia_phone_id': await service.getSetting('wa_convia_phone_id'),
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
          waSessionId: d['wa_session_id']?.toString(),
          waSessionName: d['wa_session_name']?.toString(),
          waConviaPhoneId: d['wa_convia_phone_id']?.toString(),
          waGatewayUrl: d['wa_gateway_url']?.toString(),
          waGatewayToken: d['wa_gateway_token']?.toString(),
          supabaseUrl: d['supabase_url']?.toString(),
          supabaseKey: d['supabase_key']?.toString(),
          actor: u,
        );
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }
      if (method == 'GET' && path == '/api/admin/qr') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final kelas = (req.uri.queryParameters['kelas'] ?? '').trim();
        final tok = kelas.isEmpty
            ? await service.ensureQrToken()
            : await service.ensureClassQrToken(kelas);
        return _json(res, 200, {'ok': true, 'qr_token': tok, 'kelas': kelas});
      }
      if (method == 'POST' && path == '/api/admin/qr/regenerate') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final kelas = (d['kelas']?.toString() ?? '').trim();
        final tok = kelas.isEmpty
            ? await service.regenerateQrToken()
            : await service.regenerateClassQrToken(kelas);
        return _json(res, 200, {'ok': true, 'qr_token': tok, 'kelas': kelas});
      }
      // QR untuk guru: terkunci ke kelas yang ditugaskan admin (users.kelas).
      if (method == 'GET' && path == '/api/guru/qr') {
        final u = await _requireAuth(req, res, ['guru', 'admin']);
        if (u == null) return;
        final kelas = (u['kelas']?.toString() ?? '').trim();
        if (kelas.isEmpty) {
          return _json(res, 400, {
            'ok': false,
            'message': 'Akun Anda belum ditautkan ke kelas. Minta admin mengatur kelas Anda.',
          });
        }
        return _json(res, 200, {
          'ok': true,
          'qr_token': await service.ensureClassQrToken(kelas),
          'kelas': kelas,
        });
      }
      if (method == 'POST' && path == '/api/guru/qr/regenerate') {
        final u = await _requireAuth(req, res, ['guru', 'admin']);
        if (u == null) return;
        final kelas = (u['kelas']?.toString() ?? '').trim();
        if (kelas.isEmpty) {
          return _json(res, 400, {
            'ok': false,
            'message': 'Akun Anda belum ditautkan ke kelas. Minta admin mengatur kelas Anda.',
          });
        }
        return _json(res, 200, {
          'ok': true,
          'qr_token': await service.regenerateClassQrToken(kelas),
          'kelas': kelas,
        });
      }

      // ---------- OpenWA Session Management ----------
      if (method == 'POST' && path == '/api/admin/openwa/session') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final name = d['name']?.toString() ?? 'sihadir';
        final r = await service.openwaCreateSession(sessionName: name);
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path.startsWith('/api/admin/openwa/session/')) {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final sessionId = path.substring('/api/admin/openwa/session/'.length);
        if (method == 'POST' && path.endsWith('/start')) {
          final r = await service.openwaStartSession(sessionId);
          return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
        }
        return _json(res, 404, {'ok': false, 'message': 'Endpoint tidak ditemukan'});
      }
      if (method == 'GET' && path.startsWith('/api/admin/openwa/session/')) {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final sessionId = path.substring('/api/admin/openwa/session/'.length);
        if (path.endsWith('/qr')) {
          final r = await service.openwaGetQr(sessionId);
          return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
        }
        final r = await service.openwaStatus(sessionId);
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'GET' && path == '/api/admin/db') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final verify = await service.store.verify();
        return _json(res, 200, {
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
          return _json(res, 400, {'ok': false, 'message': 'Node tidak dikenal'});
        }
        await service.store.setDown(node, d['down'] == true);
        return _json(res, 200, {'ok': true, 'active': service.store.activeNode});
      }
      if (method == 'POST' && path == '/api/admin/db/sync') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        return _json(res, 200, {'ok': true, 'copied': await service.store.reconcile()});
      }
      if (method == 'POST' && path == '/api/admin/supabase/push') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final r = await service.pushToSupabase(actor: u);
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'POST' && path == '/api/admin/supabase/pull') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final r = await service.pullFromSupabase(actor: u);
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'GET' && path == '/api/admin/backup') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final data = await service.exportBackup(u);
        return _json(res, 200, {'ok': true, ...data});
      }
      if (method == 'POST' && path == '/api/admin/restore') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final count = await service.importBackup(u, d);
        return _json(res, 200, {'ok': true, 'restored': count});
      }

      // ---------- Holidays & Teacher Attendance ----------
      if (method == 'GET' && path == '/api/admin/holidays') {
        final u = await _requireAuth(req, res, ['admin', 'guru', 'bk']);
        if (u == null) return;
        return _json(res, 200, {'ok': true, 'holidays': await service.listHolidays()});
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
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
      }
      if (method == 'DELETE' && path.startsWith('/api/admin/holidays/')) {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final id = path.substring('/api/admin/holidays/'.length);
        final r = await service.deleteHoliday(id, actor: u);
        return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
      }

      // ---------- Master CRUD ----------
      if (method == 'POST' && path == '/api/admin/import') {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final d = await _readJson(req);
        final filename = (d['filename']?.toString() ?? '').toLowerCase();
        final b64 = d['content_base64']?.toString() ?? '';
        if (b64.isEmpty) return _json(res, 400, {'ok': false, 'message': 'File kosong'});
        final rawBytes = base64Decode(b64);
        final out = filename.endsWith('.xlsx')
            ? await service.importStudentsExcel(rawBytes)
            : await service.importStudentsCsv(utf8.decode(rawBytes));
        return _json(res, 200, {'ok': true, 'added': out.added, 'skipped': out.skipped});
      }

      final adminEntMatch = RegExp(r'^/api/admin/(students|kelas|users)(?:/([^/]+))?$').firstMatch(path);
      if (adminEntMatch != null) {
        final u = await _requireAuth(req, res, ['admin']);
        if (u == null) return;
        final ent = adminEntMatch.group(1)!;
        final id = adminEntMatch.group(2);
        if (method == 'GET' && id == null) {
          return _json(res, 200, {'ok': true, 'rows': await service.listEntity(ent, actor: u)});
        }
        if (method == 'POST' && id == null) {
          final d = await _readJson(req);
          final r = await service.addEntity(ent, d, actor: u);
          return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message, ...r.data});
        }
        if (method == 'PUT' && id != null) {
          final d = await _readJson(req);
          final r = await service.editEntity(ent, id, d, actor: u);
          return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
        }
        if (method == 'DELETE' && id != null) {
          final r = await service.deleteEntity(ent, id, currentUserId: u['id']?.toString(), actor: u);
          return _json(res, r.ok ? 200 : 400, {'ok': r.ok, 'message': r.message});
        }
      }

      // ---------- Wali ----------
      if (method == 'GET' && path == '/api/wali') {
        final u = await _requireAuth(req, res, ['wali']);
        if (u == null) return;
        final r = await service.getWaliData(u);
        return _json(res, r.ok ? 200 : 404, {'ok': r.ok, 'message': r.message, ...r.data});
      }

      return _json(res, 404, {'ok': false, 'message': 'Endpoint tidak ditemukan'});
    } catch (e) {
      return _json(res, 500, {'ok': false, 'message': 'Server error: $e'});
    }
  }
}
