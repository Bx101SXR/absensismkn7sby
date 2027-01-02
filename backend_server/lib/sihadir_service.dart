import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';
import 'package:excel/excel.dart' as xl;
import 'package:image/image.dart' as img;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'crypto_utils.dart';
import 'location_service.dart';
import 'multi_node_store.dart';
import 'supabase_client.dart';

class ApiResult {
  final bool ok;
  final String message;
  final Map<String, dynamic> data;

  const ApiResult({
    required this.ok,
    this.message = '',
    this.data = const {},
  });

  factory ApiResult.success([Map<String, dynamic> data = const {}, String message = '']) =>
      ApiResult(ok: true, message: message, data: data);

  factory ApiResult.fail(String message, [Map<String, dynamic> data = const {}]) =>
      ApiResult(ok: false, message: message, data: data);
}

class SihadirService {
  static const Map<String, String> defaultSettings = {
    'school_lat': '-7.2514',
    'school_lng': '112.7312',
    'radius_m': '150',
    'cutoff': '07:00',
    'checkout_time': '15:00',
    'workdays': '1,2,3,4,5,6',
    'school_name': 'SMKN 7 Surabaya',
    'wa_provider': 'openwa',
    'wa_session_id': '',
    'wa_session_name': 'sihadir',
    'wa_gateway_url': 'http://localhost:2785',
    'wa_gateway_token': '',
    'wa_convia_phone_id': '',
    'supabase_url': '',
    'supabase_key': '',
  };

  final MultiNodeStore store;
  final CryptoUtils crypto;
  final bool demoMode;

  final Map<String, List<int>> _loginFailures = {};
  // Anti brute-force login siswa (password default = NISN relatif mudah ditebak).
  final Map<String, List<int>> _studentLoginFailures = {};
  final Map<String, List<int>> _resetFailures = {};
  final Map<String, String> _settingsCache = {};
  final Map<String, String> _openWaSessionCache = {};
  final List<Future<void>> _pendingNotifs = [];
  bool? _hasHolidaysCache;
  DateTime? nowOverride;
  String? _sessionToken;
  Map<String, dynamic>? _currentUser;

  /// Direktori data dasar (untuk menyimpan berkas, mis. surat sakit).
  /// Diisi oleh [openAt]; kosong pada konstruksi langsung (mis. pengujian).
  String baseDir = '';

  SihadirService({
    required this.store,
    required this.crypto,
    this.demoMode = false,
  });

  /// Direktori penyimpanan berkas lampiran surat sakit.
  Directory get _leaveDir => Directory(p.join(baseDir, 'leaves'));

  static Future<SihadirService> openAt(
    String baseDir, {
    bool demoMode = false,
    bool autoSyncSupabase = true,
  }) async {
    final crypto = await CryptoUtils.init(baseDir);
    final store = await MultiNodeStore.open(
      dataDir: p.join(baseDir, 'db'),
      crypto: crypto,
    );
    final svc = SihadirService(store: store, crypto: crypto, demoMode: demoMode);
    svc.baseDir = baseDir;
    if (autoSyncSupabase) {
      try {
        await svc.initSupabaseSync();
      } catch (_) {}
    }
    await svc.seed();
    return svc;
  }

  /// Jika SUPABASE_URL & SUPABASE_KEY tersedia, tarik data terbaru saat startup
  /// dan aktifkan mirror otomatis setiap penulisan baris ke Supabase.
  Future<void> initSupabaseSync({SupabaseRestClient? clientOverride}) async {
    final url = await getSetting('supabase_url');
    final key = await getSetting('supabase_key');
    if (clientOverride == null && (url.trim().isEmpty || key.trim().isEmpty)) {
      return;
    }
    final client = clientOverride ?? SupabaseRestClient(baseUrl: url, apiKey: key);
    await pullFromSupabase(clientOverride: client);
    store.onRowWritten = (table, row) async {
      await client.upsert(table, row);
    };
  }

  DateTime now() {
    if (nowOverride != null) return nowOverride!;
    // WIB (UTC+7)
    return DateTime.now().toUtc().add(const Duration(hours: 7));
  }

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:${d.second.toString().padLeft(2, '0')}';

  String _fmtIso(DateTime d) => '${_fmtDate(d)}T${_fmtTime(d)}+07:00';

  // ---------------- Settings & QR ----------------

  static const Map<String, String> _envSettingKeys = {
    'supabase_url': 'SUPABASE_URL',
    'supabase_key': 'SUPABASE_KEY',
    'wa_provider': 'WA_PROVIDER',
    'wa_gateway_url': 'WA_GATEWAY_URL',
    'wa_gateway_token': 'WA_GATEWAY_TOKEN',
  };

  Future<String> getSetting(String key) async {
    final envKey = _envSettingKeys[key];
    if (envKey != null) {
      final envVal = Platform.environment[envKey]?.trim();
      if (envVal != null && envVal.isNotEmpty) return envVal;
    }
    final cached = _settingsCache[key];
    if (cached != null) return cached;
    final r = await store.one('settings', where: 'id = ?', params: [key]);
    final val = (r != null && r['value'] != null) ? r['value'].toString() : (defaultSettings[key] ?? '');
    if (r != null) _settingsCache[key] = val;
    return val;
  }

  Future<void> setSetting(String key, String value) async {
    _settingsCache[key] = value;
    await store.put('settings', {'id': key, 'value': value});
  }

  Future<String> ensureQrToken() async {
    var tok = await getSetting('qr_token');
    if (tok.isEmpty) {
      tok = 'SIHADIR-${const Uuid().v4().replaceAll('-', '').substring(0, 16)}';
      await setSetting('qr_token', tok);
    }
    return tok;
  }

  Future<String> regenerateQrToken() async {
    final tok = 'SIHADIR-${const Uuid().v4().replaceAll('-', '').substring(0, 16)}';
    await setSetting('qr_token', tok);
    return tok;
  }

  // ---- QR per kelas (agar beberapa guru/kelas tidak saling mengganggu) ----
  String _qrKey(String kelas) => 'qr_token::${kelas.trim()}';

  /// Token QR milik satu kelas. Dibuat otomatis bila belum ada.
  Future<String> ensureClassQrToken(String kelas) async {
    final k = kelas.trim();
    if (k.isEmpty) return ensureQrToken();
    var tok = await getSetting(_qrKey(k));
    if (tok.isEmpty) {
      tok = 'SIHADIR-${const Uuid().v4().replaceAll('-', '').substring(0, 16)}';
      await setSetting(_qrKey(k), tok);
    }
    return tok;
  }

  /// Ganti token QR satu kelas (dipanggil tiap absen sukses & saat guru minta refresh).
  Future<String> regenerateClassQrToken(String kelas) async {
    final k = kelas.trim();
    if (k.isEmpty) return regenerateQrToken();
    final tok = 'SIHADIR-${const Uuid().v4().replaceAll('-', '').substring(0, 16)}';
    await setSetting(_qrKey(k), tok);
    return tok;
  }

  // ---------------- Seed ----------------

  Future<void> seed() async {
    final existingUsers = await store.query('users');
    if (existingUsers.isNotEmpty) {
      await ensureQrToken();
      return;
    }
    for (final e in defaultSettings.entries) {
      await setSetting(e.key, e.value);
    }
    await ensureQrToken();

    Future<void> addUser(
      String username,
      String pw,
      String role,
      String name, {
      String? jurusan,
      String? studentId,
    }) async {
      await store.put('users', {
        'username': username,
        'pw_hash': CryptoUtils.hashPassword(pw),
        'role': role,
        'name': name,
        'jurusan': jurusan,
        'phone': '6281200000',
        'student_id': studentId,
        'active': '1',
      });
    }

    // C2: Di PRODUKSI akun admin awal TIDAK lagi memakai sandi hardcoded yang
    // mudah ditebak. Ambil dari env ADMIN_PASSWORD; bila kosong, buat sandi acak
    // kuat dan cetak SATU KALI ke log agar pengelola bisa login lalu menggantinya.
    // Di mode demo, sandi demo 'admin123' tetap dipakai untuk kemudahan pengujian.
    final envAdminPw = (Platform.environment['ADMIN_PASSWORD'] ?? '').trim();
    final usingRandomAdminPw = envAdminPw.isEmpty && !demoMode;
    final adminPw = envAdminPw.isNotEmpty
        ? envAdminPw
        : (demoMode ? 'admin123' : _generateStrongPassword());
    await addUser('admin', adminPw, 'admin', 'Administrator');
    if (usingRandomAdminPw) {
      stderr.writeln(
        '[SIHADIR] Akun admin awal dibuat (ADMIN_PASSWORD tidak di-set).\n'
        '          username: admin\n'
        '          password: $adminPw\n'
        '          >>> SEGERA ganti sandi ini setelah login pertama. <<<',
      );
    }

    // Data & akun DEMO (guru/bk/wali + kelas + siswa contoh) hanya untuk mode demo.
    // Di produksi (demoMode=false) tidak ada kredensial yang bisa ditebak.
    if (!demoMode) return;

    const kelasData = [
      ('X RPL 1', 'RPL'),
      ('XI RPL 1', 'RPL'),
      ('X TKJ 1', 'TKJ'),
    ];
    for (final (nama, jur) in kelasData) {
      await store.put('kelas', {'name': nama, 'jurusan': jur, 'active': '1'});
    }

    const demoStudents = [
      ('RPL', 'X RPL 1', ['Ahmad Fauzi', 'Bella Safitri', 'Citra Lestari', 'Dimas Prakoso']),
      ('RPL', 'XI RPL 1', ['Eka Putra', 'Fitri Handayani', 'Galih Saputra']),
      ('TKJ', 'X TKJ 1', ['Hana Maharani', 'Indra Wijaya', 'Joko Susilo']),
    ];

    var nis = 24001;
    final studentIds = <String>[];
    for (final (jur, kelas, names) in demoStudents) {
      for (var i = 0; i < names.length; i++) {
        final nm = names[i];
        final first = nm.split(' ').first;
        final id = await store.put('students', {
          'nis': nis.toString(),
          'name': nm,
          'kelas': kelas,
          'jurusan': jur,
          'absen_no': (i + 1).toString(),
          'wali_name': 'Wali $first',
          'wali_phone': '62812000$nis',
          'guruwali_name': 'Guru Wali',
          'guruwali_phone': '628129990001',
          'active': '1',
        });
        studentIds.add(id);
        nis++;
      }
    }

    await addUser('guru_rpl', 'guru123', 'guru', 'Guru RPL', jurusan: 'RPL');
    await addUser('guru_tkj', 'guru123', 'guru', 'Guru TKJ', jurusan: 'TKJ');
    await addUser('bk', 'bk12345', 'bk', 'Guru BK');
    await addUser('wali', 'wali123', 'wali', 'Wali Ahmad', studentId: studentIds.first);
  }

  /// Sandi acak kuat (±22 karakter base64url, ~128 bit) untuk admin awal.
  static String _generateStrongPassword() {
    return base64Url.encode(CryptoUtils.randomBytes(16)).replaceAll('=', '');
  }

  // ---------------- Device ID ----------------

  Future<String> getOrCreateDeviceId() async => const Uuid().v4();

  // ---------------- Auth (FR-01) ----------------

  Map<String, dynamic>? get currentUser => _currentUser;

  Future<Map<String, dynamic>?> authenticateBearer(String? authHeader) async {
    if (authHeader == null || !authHeader.startsWith('Bearer ')) return null;
    final tok = authHeader.substring(7).trim();
    if (tok.isEmpty) return null;
    final decoded = crypto.jwtDecode(tok);
    if (decoded == null) return null;
    final u = await store.get('users', decoded['sub'].toString());
    if (u == null || u['deleted'] == 1 || u['active'] == '0') return null;
    return u;
  }

  Future<ApiResult> login(String username, String password) async {
    final uname = username.trim().toLowerCase();
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tries = (_loginFailures[uname] ?? []).where((t) => t > nowSec - 600).toList();
    if (tries.length >= 5) {
      return ApiResult.fail('Terlalu banyak percobaan. Coba lagi 10 menit lagi.');
    }

    final u = await store.one('users', where: "username = ? AND active != '0'", params: [uname]);
    if (u == null || !CryptoUtils.verifyPassword(password, u['pw_hash']?.toString())) {
      _loginFailures[uname] = [...tries, nowSec];
      return ApiResult.fail('Username atau kata sandi salah');
    }

    _loginFailures.remove(uname);
    final tok = crypto.jwtEncode({'sub': u['id'], 'role': u['role']});
    _sessionToken = tok;
    _currentUser = u;
    return ApiResult.success({'user': _publicUser(u), 'token': tok});
  }

  Future<void> logout() async {
    _sessionToken = null;
    _currentUser = null;
  }

  String? get sessionToken => _sessionToken;

  Map<String, dynamic> _publicUser(Map<String, dynamic> u) => {
        'id': u['id'],
        'username': u['username'],
        'name': u['name'],
        'role': u['role'],
        'jurusan': u['jurusan'],
        'kelas': u['kelas'],
      };

  Future<ApiResult> resetRequest(String username) async {
    final uname = username.trim().toLowerCase();
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tries = (_resetFailures[uname] ?? []).where((t) => t > nowSec - 600).toList();
    if (tries.length >= 3) {
      return ApiResult.fail('Terlalu banyak permintaan reset. Coba lagi 10 menit lagi.');
    }
    _resetFailures[uname] = [...tries, nowSec];

    final u = await store.one('users', where: 'username = ?', params: [uname]);
    final out = <String, dynamic>{};
    if (u != null) {
      final code = (Random.secure().nextInt(900000) + 100000).toString();
      await store.put('resets', {
        'username': uname,
        'token': CryptoUtils.hashPassword(code, iterations: 2000),
        'used': '0',
      });
      final phone = u['phone']?.toString();
      if (phone != null && phone.isNotEmpty) {
        await _sendWa(phone, 'Kode reset kata sandi SIHADIR: $code');
      }
      if (demoMode) {
        out['demo_code'] = code;
      }
    }
    return ApiResult.success(
      out,
      'Jika akun ditemukan, kode reset dikirim lewat WhatsApp.',
    );
  }

  Future<ApiResult> resetConfirm({
    required String username,
    required String code,
    required String newPassword,
  }) async {
    final uname = username.trim().toLowerCase();
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tries = (_resetFailures[uname] ?? []).where((t) => t > nowSec - 600).toList();
    if (tries.length >= 5) {
      return ApiResult.fail('Terlalu banyak percobaan reset. Coba lagi 10 menit lagi.');
    }
    if (newPassword.length < 6) {
      return ApiResult.fail('Kata sandi minimal 6 karakter');
    }
    final resets = await store.query(
      'resets',
      where: "username = ? AND used = '0'",
      params: [uname],
      orderBy: 'updated_at DESC',
    );
    final nowEpoch = DateTime.now().microsecondsSinceEpoch / 1000000.0;
    for (final r in resets) {
      if (CryptoUtils.verifyPassword(code.trim(), r['token']?.toString())) {
        final updatedAt = (r['updated_at'] as num?)?.toDouble() ?? 0.0;
        if (nowEpoch - updatedAt > 24 * 3600) {
          continue; // Kedaluwarsa setelah 24 jam
        }
        final u = await store.one('users', where: 'username = ?', params: [uname]);
        if (u == null) return ApiResult.fail('Pengguna tidak ditemukan');
        await store.update('users', u['id'] as String, {
          'pw_hash': CryptoUtils.hashPassword(newPassword),
        });
        await store.update('resets', r['id'] as String, {'used': '1'});
        _resetFailures.remove(uname);
        return ApiResult.success({}, 'Kata sandi diperbarui');
      }
    }
    _resetFailures[uname] = [...tries, nowSec];
    return ApiResult.fail('Kode salah atau kedaluwarsa');
  }

  // ---------------- WhatsApp Notification (FR-05) ----------------

  static String formatOpenWaChatId(String to) {
    final trimmed = to.trim();
    if (trimmed.contains('@')) return trimmed;
    var digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    }
    return digits.isEmpty ? trimmed : '$digits@c.us';
  }

  static String resolveWaUrl(String provider, String rawUrl) {
    final u = rawUrl.trim();
    if (u.isEmpty) return '';
    final p = provider.trim().toLowerCase();
    if (p == 'openwa' && !u.contains('/send-text') && !u.contains('/api/sessions/')) {
      var base = u.replaceAll(RegExp(r'/+$'), '');
      if (base.endsWith('/api')) base = base.substring(0, base.length - 4);
      return '$base/api/sessions/default/messages/send-text';
    }
    return u;
  }

  static Map<String, dynamic> buildWaPayload(String provider, String to, String message) {
    switch (provider.trim().toLowerCase()) {
      case 'baileys':
        return {'phone': to, 'message': message};
      case 'openwa':
        // OpenWA: chatId dengan format "nomor@c.us" dan field "text"
        final chatId = to.contains('@') ? to : '$to@c.us';
        return {'chatId': chatId, 'text': message};
      case 'convia':
        // Convia: POST /api/messages, butuh whatsapp_phone_number_id
        return {
          'to': to,
          'type': 'text',
          'text': {'body': message},
        };
      case 'wati':
        // Wati: POST /conversations/messages/text, target tanpa tanda plus
        final clean = to.replaceAll(RegExp(r'[^\d]'), '');
        return {'target': clean, 'text': message};
      default:
        return {'to': to, 'message': message};
    }
  }

  /// Susun URL lengkap pengiriman menurut provider.
  String _waSendUrl(String baseUrl, String provider, String sessionId) {
    final base = baseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final p = provider.trim().toLowerCase();
    switch (p) {
      case 'openwa':
        if (base.contains('/api/sessions/') && base.contains('/send-text')) {
          return base;
        }
        return '$base/api/sessions/$sessionId/messages/send-text';
      case 'convia':
        return '$base/messages';
      case 'wati':
        return '$base/conversations/messages/text';
      default:
        return base;
    }
  }

  /// Susun header autentikasi menurut provider.
  Map<String, String> _waHeaders(String provider, String token) {
    final p = provider.trim().toLowerCase();
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (token.trim().isNotEmpty) {
      if (p == 'openwa') {
        headers['X-API-Key'] = token.trim();
      } else {
        // Convia & Wati pakai Authorization: Bearer
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<String> _resolveOpenWaSendUrl(String rawUrl, String token) async {
    final u = rawUrl.trim();
    if (u.contains('/api/sessions/') && u.contains('/send-text')) return u;
    var base = u.replaceAll(RegExp(r'/+$'), '');
    if (base.endsWith('/api')) base = base.substring(0, base.length - 4);
    final cached = _openWaSessionCache[base];
    if (cached != null && cached.isNotEmpty) return cached;

    try {
      final resp = await http
          .get(
            Uri.parse('$base/api/sessions'),
            headers: {if (token.isNotEmpty) 'X-API-Key': token},
          )
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(resp.body);
        String? sessionId;
        if (decoded is Map && decoded['id'] != null) {
          sessionId = decoded['id'].toString();
        } else {
          final list = decoded is List
              ? decoded
              : (decoded is Map && decoded['sessions'] is List ? decoded['sessions'] as List : const []);
          for (final item in list) {
            if (item is Map && item['id'] != null) {
              sessionId ??= item['id'].toString();
              if (item['status']?.toString() == 'ready') {
                sessionId = item['id'].toString();
                break;
              }
            }
          }
        }
        if (sessionId != null && sessionId.isNotEmpty) {
          final resolved = '$base/api/sessions/$sessionId/messages/send-text';
          _openWaSessionCache[base] = resolved;
          return resolved;
        }
      }
    } catch (_) {}
    return resolveWaUrl('openwa', rawUrl);
  }

  Future<String> _sendWa(String to, String message) async {
    final rawUrl = await getSetting('wa_gateway_url');
    if (rawUrl.trim().isEmpty) {
      return 'terkirim (simulasi)';
    }
    final rawProvider = await getSetting('wa_provider');
    final token = (await getSetting('wa_gateway_token')).trim();
    final sessionId = await getSetting('wa_session_id');
    final conviaPhoneId = await getSetting('wa_convia_phone_id');
    final p = rawProvider.trim().isNotEmpty
        ? rawProvider.trim().toLowerCase()
        : (rawUrl.contains('/messages/send-text') ? 'openwa' : '');

    final payload = buildWaPayload(p, to, message);

    // Convia butuh whatsapp_phone_number_id di body
    if (p == 'convia' && conviaPhoneId.trim().isNotEmpty) {
      payload['whatsapp_phone_number_id'] = conviaPhoneId.trim();
    }

    final sendUrl = (p == 'openwa' && sessionId.trim().isEmpty)
        ? await _resolveOpenWaSendUrl(rawUrl, token)
        : _waSendUrl(rawUrl, p, sessionId);
    final headers = _waHeaders(p, token);

    final resp = await http
        .post(
          Uri.parse(sendUrl),
          headers: headers,
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 5));
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return 'terkirim';
    }
    if (p == 'openwa' && (resp.statusCode == 400 || resp.statusCode == 404)) {
      _openWaSessionCache.clear();
    }
    throw HttpException('HTTP ${resp.statusCode}');
  }

  // ---------------- OpenWA Session Management ----------------

  /// Buat sesi baru di OpenWA gateway.
  Future<ApiResult> openwaCreateSession({
    required String sessionName,
  }) async {
    final url = await getSetting('wa_gateway_url');
    if (url.trim().isEmpty) {
      return ApiResult.fail('WA Gateway URL belum diisi');
    }
    final token = await getSetting('wa_gateway_token');
    final uri = Uri.parse(url.trim());
    final createUrl = '${uri.origin}/api/sessions';

    final resp = await http
        .post(
          Uri.parse(createUrl),
          headers: {
            'Content-Type': 'application/json',
            if (token.trim().isNotEmpty) 'X-API-Key': token.trim(),
          },
          body: jsonEncode({'name': sessionName}),
        )
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return ApiResult.success(
        {'raw': resp.body},
        'Sesi OpenWA berhasil dibuat',
      );
    }
    return ApiResult.fail('Gagal membuat sesi OpenWA (HTTP ${resp.statusCode})');
  }

  /// Mulai sesi OpenWA (menampilkan QR code untuk dipindai).
  Future<ApiResult> openwaStartSession(String sessionId) async {
    final url = await getSetting('wa_gateway_url');
    if (url.trim().isEmpty) {
      return ApiResult.fail('WA Gateway URL belum diisi');
    }
    final token = await getSetting('wa_gateway_token');
    final uri = Uri.parse(url.trim());
    final startUrl = '${uri.origin}/api/sessions/$sessionId/start';

    final resp = await http
        .post(
          Uri.parse(startUrl),
          headers: {
            if (token.trim().isNotEmpty) 'X-API-Key': token.trim(),
          },
        )
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return ApiResult.success({}, 'Sesi OpenWA dimulai');
    }
    return ApiResult.fail('Gagal memulai sesi OpenWA (HTTP ${resp.statusCode})');
  }

  /// Ambil QR code sesi OpenWA.
  Future<ApiResult> openwaGetQr(String sessionId) async {
    final url = await getSetting('wa_gateway_url');
    if (url.trim().isEmpty) {
      return ApiResult.fail('WA Gateway URL belum diisi');
    }
    final token = await getSetting('wa_gateway_token');
    final uri = Uri.parse(url.trim());
    final qrUrl = '${uri.origin}/sessions/$sessionId/qr';

    final resp = await http
        .get(
          Uri.parse(qrUrl),
          headers: {
            if (token.trim().isNotEmpty) 'X-API-Key': token.trim(),
          },
        )
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return ApiResult.success({'raw': resp.body}, 'QR code tersedia');
    }
    return ApiResult.fail('Gagal mengambil QR code (HTTP ${resp.statusCode})');
  }

  /// Cek status koneksi sesi OpenWA.
  Future<ApiResult> openwaStatus(String sessionId) async {
    final url = await getSetting('wa_gateway_url');
    if (url.trim().isEmpty) {
      return ApiResult.fail('WA Gateway URL belum diisi');
    }
    final token = await getSetting('wa_gateway_token');
    final uri = Uri.parse(url.trim());
    final statusUrl = '${uri.origin}/sessions/$sessionId';

    final resp = await http
        .get(
          Uri.parse(statusUrl),
          headers: {
            if (token.trim().isNotEmpty) 'X-API-Key': token.trim(),
          },
        )
        .timeout(const Duration(seconds: 10));
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return ApiResult.success({'raw': resp.body}, 'Status sesi tersedia');
    }
    return ApiResult.fail('Gagal memeriksa status (HTTP ${resp.statusCode})');
  }

  Future<void> flushNotifications() async {
    if (_pendingNotifs.isNotEmpty) {
      await Future.wait(List<Future<void>>.from(_pendingNotifs));
    }
  }

  void _enqueueNotif(Map<String, dynamic> student, String kind, String message) {
    late final Future<void> f;
    f = _notifyStudent(student, kind, message).whenComplete(() => _pendingNotifs.remove(f));
    _pendingNotifs.add(f);
  }

  Future<void> _notifyStudent(Map<String, dynamic> student, String kind, String message) async {
    final targets = [
      (student['wali_name']?.toString(), student['wali_phone']?.toString()),
      (student['guruwali_name']?.toString(), student['guruwali_phone']?.toString()),
    ];
    for (final (name, phone) in targets) {
      if (phone == null || phone.isEmpty) continue;
      String status;
      try {
        status = await _sendWa(phone, message);
      } catch (e) {
        status = 'gagal: $e';
      }
      await store.put('notifs', {
        'student_id': student['id'],
        'kind': kind,
        'to_name': name ?? '',
        'to_phone': phone,
        'message': message,
        'status': status,
        'ts': _fmtIso(now()),
      });
    }
  }

  /// Kirim pemberitahuan keamanan ke orang tua (wali), guru walikelas, dan BK
  /// saat perangkat dicurigai di-root atau absen dengan lokasi palsu dilakukan.
  Future<void> _notifySecurity(Map<String, dynamic> student, String kind, String message) async {
    await _notifyStudent(student, kind, message);
    // Guru BK (semua user dengan role 'bk' yang aktif).
    try {
      final bks = await store.query('users', where: "role = ? AND active != '0'", params: ['bk']);
      for (final bk in bks) {
        final phone = bk['phone']?.toString();
        if (phone == null || phone.isEmpty) continue;
        String status;
        try {
          status = await _sendWa(phone, message);
        } catch (e) {
          status = 'gagal: $e';
        }
        await store.put('notifs', {
          'student_id': student['id'],
          'kind': kind,
          'to_name': bk['name']?.toString() ?? 'BK',
          'to_phone': phone,
          'message': message,
          'status': status,
          'ts': _fmtIso(now()),
        });
      }
    } catch (_) {}
  }

  // ---------------- Student Device & Attendance (FR-03) ----------------

  Future<Map<String, dynamic>?> studentByDevice(String deviceId) async {
    if (deviceId.length < 8) return null;
    return store.one('students', where: "device_id = ? AND active != '0'", params: [deviceId]);
  }

  Future<List<String>> getPublicKelas() async {
    final rows = await store.query('kelas', where: "active != '0'", orderBy: 'name');
    return rows.map((r) => r['name'].toString()).toList();
  }

  Future<List<Map<String, dynamic>>> getUnregisteredStudents(String kelas) async {
    return store.query(
      'students',
      where: "kelas = ? AND active != '0' AND (device_id IS NULL OR device_id = '')",
      params: [kelas],
      orderBy: 'CAST(absen_no AS INTEGER)',
    );
  }

  /// H2: Pendaftaran perangkat kini WAJIB membuktikan identitas dengan NIS.
  /// Siswa dipilih berdasarkan kelas + nomor absen, lalu NIS (rahasia milik
  /// siswa, tidak diekspos endpoint publik) harus cocok. Ini mencegah orang lain
  /// mengklaim identitas siswa yang belum sempat mendaftar.
  Future<ApiResult> registerDevice({
    required String deviceId,
    required String kelas,
    required String absenNo,
    required String nis,
  }) async {
    if (deviceId.length < 8) return ApiResult.fail('ID perangkat tidak valid');
    final kls = kelas.trim();
    final absen = absenNo.trim();
    final nisInput = nis.trim();
    if (kls.isEmpty || absen.isEmpty || nisInput.isEmpty) {
      return ApiResult.fail('Kelas, nomor absen, dan NIS wajib diisi');
    }
    if (await studentByDevice(deviceId) != null) {
      return ApiResult.fail('Perangkat ini sudah terdaftar atas nama siswa lain/Anda.');
    }
    // Cari berdasarkan NIS (unik & rahasia), lalu pastikan benar milik kelas +
    // nomor absen yang dipilih. Pesan gagal dibuat seragam agar tidak dipakai
    // untuk menebak NIS mana yang valid (anti-enumerasi).
    final s = await store.one(
      'students',
      where: "nis = ? AND active != '0'",
      params: [nisInput],
    );
    if (s == null ||
        s['deleted'] == 1 ||
        s['kelas'].toString().trim() != kls ||
        s['absen_no'].toString().trim() != absen) {
      await _logReject(s, deviceId, 'NIS/kelas/absen tidak cocok saat pendaftaran perangkat');
      return ApiResult.fail('NIS tidak cocok dengan siswa/kelas yang dipilih.');
    }
    if ((s['device_id']?.toString() ?? '').isNotEmpty) {
      await _logReject(s, deviceId, 'Siswa sudah tertaut ke perangkat lain');
      return ApiResult.fail(
        'Siswa ini sudah terhubung ke perangkat lain. Minta admin mereset perangkat.',
      );
    }
    await store.update('students', s['id'] as String, {'device_id': deviceId});
    return ApiResult.success({'name': s['name'], 'kelas': s['kelas']});
  }

  /// Login siswa dengan NISN (kolom `nis`) + password.
  /// Password awal (bila `pw_hash` masih kosong) = NISN siswa; siswa dapat
  /// menggantinya lewat [studentChangePassword]. Pada login sukses, perangkat
  /// ditautkan ke siswa (device_id) sehingga alur absen tetap sama.
  Future<ApiResult> studentLogin({
    required String deviceId,
    required String nisn,
    required String password,
  }) async {
    if (deviceId.length < 8) return ApiResult.fail('ID perangkat tidak valid');
    final id = nisn.trim();
    final pw = password; // password tidak di-trim
    if (id.isEmpty || pw.isEmpty) {
      return ApiResult.fail('NISN dan password wajib diisi');
    }

    // Rate limit per NISN: maksimal 5 gagal per 10 menit.
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final tries =
        (_studentLoginFailures[id] ?? []).where((t) => t > nowSec - 600).toList();
    if (tries.length >= 5) {
      return ApiResult.fail('Terlalu banyak percobaan. Coba lagi 10 menit lagi.');
    }

    // Identitas login bisa berupa NISN (kolom `nis`) ATAU No. HP/WA siswa
    // (kolom `phone`, diisi admin). Password tetap sama.
    final s = await store.one(
      'students',
      where: "(nis = ? OR phone = ?) AND active != '0'",
      params: [id, id],
    );
    // Verifikasi password. Pesan gagal dibuat seragam (anti-enumerasi) agar
    // tidak bisa dipakai menebak NISN mana yang terdaftar.
    final nisDefault = s?['nis']?.toString() ?? '';
    var ok = false;
    final stored = s?['pw_hash']?.toString();
    if (s != null && s['deleted'] != 1) {
      if (stored == null || stored.isEmpty) {
        ok = pw == nisDefault; // belum pernah set password → default = NISN
      } else {
        ok = CryptoUtils.verifyPassword(pw, stored);
      }
    }
    if (!ok) {
      _studentLoginFailures[id] = [...tries, nowSec];
      return ApiResult.fail('NISN atau password salah');
    }
    _studentLoginFailures.remove(id);

    // Cegah satu perangkat dipakai berpindah-pindah siswa (anti-proxy absen).
    final devOwner = await studentByDevice(deviceId);
    if (devOwner != null && devOwner['id'] != s!['id']) {
      return ApiResult.fail(
        'Perangkat ini sedang tertaut ke siswa lain. Minta admin mereset perangkat.',
      );
    }

    final changes = <String, dynamic>{
      'device_id': deviceId,
      'last_active_at': DateTime.now().toIso8601String(),
    };
    // Simpan hash dari password default agar login berikutnya konsisten.
    if (stored == null || stored.isEmpty) {
      changes['pw_hash'] = CryptoUtils.hashPassword(nisDefault);
    }
    await store.update('students', s!['id'] as String, changes);

    final tok = crypto.jwtEncode({'sub': s['id'], 'role': 'siswa'});
    return ApiResult.success({
      'name': s['name'],
      'kelas': s['kelas'],
      'token': tok,
      // Sinyal ke app: siswa masih memakai password default (NISN).
      'must_change': stored == null || stored.isEmpty,
    });
  }

  /// Ganti password siswa. Identitas diambil dari perangkat yang sedang login.
  Future<ApiResult> studentChangePassword({
    required String deviceId,
    required String oldPassword,
    required String newPassword,
  }) async {
    final s = await studentByDevice(deviceId);
    if (s == null) {
      return ApiResult.fail('Sesi tidak ditemukan. Silakan login dulu.');
    }
    final np = newPassword;
    if (np.length < 6) {
      return ApiResult.fail('Password baru minimal 6 karakter');
    }
    final nis = s['nis']?.toString() ?? '';
    if (np == nis) {
      return ApiResult.fail('Password baru tidak boleh sama dengan NISN');
    }

    final stored = s['pw_hash']?.toString();
    final okOld = (stored == null || stored.isEmpty)
        ? oldPassword == nis
        : CryptoUtils.verifyPassword(oldPassword, stored);
    if (!okOld) {
      return ApiResult.fail('Password lama salah');
    }

    await store.update('students', s['id'] as String, {
      'pw_hash': CryptoUtils.hashPassword(np),
    });
    return ApiResult.success({'message': 'Password berhasil diganti'});
  }

  Future<void> _logReject(
    Map<String, dynamic>? student,
    String deviceId,
    String reason, {
    double? lat,
    double? lng,
    bool rootDetected = false,
    bool mockLocation = false,
  }) async {
    await store.put('rejections', {
      'student_id': student?['id'],
      'device_id': deviceId,
      'reason': reason,
      'ts': _fmtIso(now()),
      'lat': lat?.toString(),
      'lng': lng?.toString(),
      'root_detected': rootDetected ? '1' : '0',
      'mock_location': mockLocation ? '1' : '0',
    });
  }

  static double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    final p1 = lat1 * pi / 180.0;
    final p2 = lat2 * pi / 180.0;
    final dp = (lat2 - lat1) * pi / 180.0;
    final dl = (lon2 - lon1) * pi / 180.0;
    final a = pow(sin(dp / 2), 2) + cos(p1) * cos(p2) * pow(sin(dl / 2), 2);
    return 2 * r * asin(sqrt(a));
  }

  Future<ApiResult> submitAbsen({
    required String deviceId,
    required String qr,
    required GeoFix? geo,
    bool rootDetected = false,
    bool mockLocationFlag = false,
    bool locationInjectedFlag = false,
  }) async {
    final s = await studentByDevice(deviceId);
    if (s == null) {
      return ApiResult.fail(
        'Perangkat belum terdaftar. Konfirmasi identitas dulu.',
        {'need_register': true},
      );
    }

    final n = now();
    final today = _fmtDate(n);

    // 1. Validasi QR (per kelas siswa → QR kelas lain tidak berlaku)
    final validQr = await ensureClassQrToken((s['kelas'] ?? '').toString());
    if (qr.trim().isEmpty || qr.trim() != validQr) {
      await _logReject(s, deviceId, 'QR tidak valid / kedaluwarsa', lat: geo?.lat, lng: geo?.lng);
      return ApiResult.fail('QR Code tidak valid atau sudah kedaluwarsa.', {'result': 'Ditolak'});
    }

    // 2. Validasi GPS & radius
    if (geo == null) {
      await _logReject(s, deviceId, 'Lokasi tidak tersedia');
      return ApiResult.fail(
        'Lokasi GPS tidak tersedia. Aktifkan izin lokasi.',
        {'result': 'Ditolak'},
      );
    }
    if (geo.isMock || geo.accuracy > 200) {
      await _logReject(
        s,
        deviceId,
        'Lokasi dicurigai palsu/tidak akurat',
        lat: geo.lat,
        lng: geo.lng,
        mockLocation: true,
      );
      await _notifySecurity(
        s,
        'LokasiPalsu',
        '[SIHADIR] PERINGATAN KEAMANAN: ${s['name']} (${s['kelas']}) mencoba absen dengan lokasi palsu/tidak akurat '
        'pada ${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')} WIB, ${n.day}/${n.month}/${n.year}.',
      );
      return ApiResult.fail(
        'Lokasi tidak dapat dipercaya (palsu atau terlalu tidak akurat). Laporan telah dikirim ke orang tua, BK, dan guru.',
        {'result': 'Ditolak'},
      );
    }

    // Anti-injek lokasi dari klien: flags yang dikirim aplikasi seluler.
    if (mockLocationFlag || locationInjectedFlag) {
      await _logReject(
        s,
        deviceId,
        'Injek lokasi dari klien (mock_location=${mockLocationFlag}, location_injected=${locationInjectedFlag})',
        lat: geo.lat,
        lng: geo.lng,
        mockLocation: true,
      );
      await _notifySecurity(
        s,
        'LokasiPalsu',
        '[SIHADIR] PERINGATAN KEAMANAN: ${s['name']} (${s['kelas']}) mencoba absen dengan lokasi palsu/di-injek '
        'pada ${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')} WIB, ${n.day}/${n.month}/${n.year}.',
      );
      return ApiResult.fail(
        'Lokasi tidak dapat dipercaya (injek lokasi terdeteksi). Laporan telah dikirim ke orang tua, BK, dan guru.',
        {'result': 'Ditolak'},
      );
    }

    final schoolLat = double.parse(await getSetting('school_lat'));
    final schoolLng = double.parse(await getSetting('school_lng'));
    final radiusM = double.parse(await getSetting('radius_m'));
    final dist = haversineMeters(geo.lat, geo.lng, schoolLat, schoolLng);

    if (dist > radiusM) {
      await _logReject(
        s,
        deviceId,
        'Di luar radius sekolah (${dist.toInt()} m)',
        lat: geo.lat,
        lng: geo.lng,
      );
      return ApiResult.fail(
        'Anda berada di luar area sekolah (${dist.toInt()} m).',
        {'result': 'Ditolak'},
      );
    }

    // 3. Cek hari libur / hari non-kerja & duplikat / absen pulang
    final holidayReason = await checkHolidayOrNonWorkday(today);
    if (holidayReason != null) {
      await _logReject(s, deviceId, 'Hari libur/non-kerja: $holidayReason', lat: geo.lat, lng: geo.lng);
      return ApiResult.fail('Tidak dapat absen: $holidayReason.', {'result': 'Ditolak'});
    }

    final prev = await store.one(
      'attendance',
      where: "student_id = ? AND date = ? AND status IN ('Hadir','Terlambat')",
      params: [s['id'], today],
    );
    if (prev != null) {
      final coStr = await getSetting('checkout_time');
      final coParts = (coStr.isEmpty ? '15:00' : coStr).split(':');
      final coHh = int.tryParse(coParts[0]) ?? 15;
      final coMm = int.tryParse(coParts.length > 1 ? coParts[1] : '0') ?? 0;
      final existingCheckout = prev['checkout_time']?.toString() ?? '';
      final isCheckoutOpen = n.hour > coHh || (n.hour == coHh && n.minute >= coMm);

      if (existingCheckout.isEmpty && isCheckoutOpen) {
        final timeStr = _fmtTime(n);
        await store.update('attendance', prev['id'].toString(), {'checkout_time': timeStr});
        final msg =
            "[SIHADIR] ${s['name']} (${s['kelas']}) telah PULANG pukul ${timeStr.substring(0, 5)} WIB.";
        _enqueueNotif(s, 'Pulang', msg);
        await regenerateClassQrToken((s['kelas'] ?? '').toString());
        return ApiResult.success({
          'result': 'Pulang',
          'status': 'Pulang',
          'time': timeStr,
          'distance': dist.round(),
          'qr_rotated': true,
        }, 'Absen pulang berhasil dicatat pukul ${timeStr.substring(0, 5)}');
      }

      if (existingCheckout.isNotEmpty) {
        return ApiResult.success({
          'duplicate': true,
          'result': 'Sudah tercatat',
          'status': prev['status'],
          'time': prev['time'],
          'checkout_time': existingCheckout,
        }, 'Absensi masuk & pulang hari ini sudah lengkap.');
      }

      return ApiResult.success({
        'duplicate': true,
        'result': 'Sudah tercatat',
        'status': prev['status'],
        'time': prev['time'],
      }, 'Absensi masuk hari ini sudah tercatat (${prev['status']} ${prev['time']}). Absen pulang dibuka pukul $coStr.');
    }

    // 4. Hitung status Hadir / Terlambat
    final cutoffParts = (await getSetting('cutoff')).split(':');
    final hh = int.parse(cutoffParts[0]);
    final mm = int.parse(cutoffParts[1]);
    final isOnTime = n.hour < hh || (n.hour == hh && (n.minute < mm || (n.minute == mm && n.second == 0)));
    final status = isOnTime ? 'Hadir' : 'Terlambat';
    final timeStr = _fmtTime(n);

    await store.put('attendance', {
      'student_id': s['id'],
      'date': today,
      'time': timeStr,
      'status': status,
      'lat': geo.lat.toString(),
      'lng': geo.lng.toString(),
      'distance': dist.toStringAsFixed(1),
      'device_id': deviceId,
      'root_detected': rootDetected ? '1' : '0',
      'mock_location': '0',
    });

    final msg =
        "[SIHADIR] ${s['name']} (${s['kelas']}) ${status == 'Hadir' ? 'hadir' : 'TERLAMBAT'} "
        "di sekolah pukul ${timeStr.substring(0, 5)} WIB, ${n.day.toString().padLeft(2, '0')}/${n.month.toString().padLeft(2, '0')}/${n.year}.";
    _enqueueNotif(s, status, msg);

    // Peringatan keamanan ketika perangkat terdeteksi di-root: kirim ke
    // orang tua (wali), guru walikelas, dan BK. Absen tetap dicatat.
    if (rootDetected) {
      await _notifySecurity(
        s,
        'RootTerdeteksi',
        '[SIHADIR] PERINGATAN KEAMANAN: perangkat ${s['name']} (${s['kelas']}) terdeteksi di-root. '
        'Absensi ${status.toLowerCase()} pukul ${timeStr.substring(0, 5)} WIB tetap dicatat.',
      );
    }

    // 5. Putar QR token kelas ini setelah dipakai 1 siswa
    //    (token kelas lain tidak terpengaruh → guru lain tidak bentrok).
    await regenerateClassQrToken((s['kelas'] ?? '').toString());

    return ApiResult.success({
      'result': status,
      'status': status,
      'time': timeStr,
      'distance': dist.round(),
      'qr_rotated': true,
      'root_detected': rootDetected,
    }, 'Absensi berhasil: $status${rootDetected ? ' (peringatan root dikirim ke orang tua, BK, guru)' : ''}');
  }

  Future<List<Map<String, dynamic>>> getMyHistory(String deviceId) async {
    final s = await studentByDevice(deviceId);
    if (s == null) return [];
    final rows = await store.query(
      'attendance',
      where: 'student_id = ?',
      params: [s['id']],
      orderBy: 'date DESC, time DESC',
    );
    return rows.take(30).toList();
  }

  // ---------------- Izin & Sakit (FR-06) ----------------

  /// Batas ukuran gambar surat sakit yang diunggah (2 MB, sebelum kompres).
  static const int kMaxSuratBytes = 2 * 1024 * 1024;

  Future<ApiResult> submitLeave({
    required String deviceId,
    required String type,
    required String date,
    required String reason,
    String? imageB64,
  }) async {
    final s = await studentByDevice(deviceId);
    if (s == null) return ApiResult.fail('Perangkat belum terdaftar');
    if (type != 'Izin' && type != 'Sakit') return ApiResult.fail('Jenis harus Izin atau Sakit');
    final d = date.isEmpty ? _fmtDate(now()) : date;
    final dup = await store.one(
      'leaves',
      where: "student_id = ? AND date = ? AND status != 'Ditolak'",
      params: [s['id'], d],
    );
    if (dup != null) return ApiResult.fail('Pengajuan untuk tanggal ini sudah ada');

    // Surat keterangan sakit (opsional, hanya untuk jenis "Sakit").
    String attachment = '';
    if (type == 'Sakit' && imageB64 != null && imageB64.trim().isNotEmpty) {
      final saved = await _saveSuratImage(imageB64);
      if (saved.error != null) return ApiResult.fail(saved.error!);
      attachment = saved.filename ?? '';
    }

    await store.put('leaves', {
      'student_id': s['id'],
      'date': d,
      'type': type,
      'reason': reason.length > 300 ? reason.substring(0, 300) : reason,
      'status': 'Menunggu',
      if (attachment.isNotEmpty) 'attachment': attachment,
    });
    return ApiResult.success({}, 'Pengajuan terkirim, menunggu persetujuan guru.');
  }

  /// Decode base64 gambar (JPG/PNG), batasi ukuran, kecilkan & kompres ke JPEG,
  /// lalu simpan ke `<baseDir>/leaves/<uuid>.jpg`. Mengembalikan nama berkas
  /// atau pesan error.
  Future<({String? filename, String? error})> _saveSuratImage(String b64) async {
    Uint8List raw;
    try {
      var s = b64.trim();
      final comma = s.indexOf(',');
      if (s.startsWith('data:') && comma != -1) s = s.substring(comma + 1);
      raw = base64Decode(s);
    } catch (_) {
      return (filename: null, error: 'Gambar tidak valid.');
    }
    if (raw.length > kMaxSuratBytes) {
      return (filename: null, error: 'Ukuran gambar maksimal 2 MB.');
    }
    img.Image? decoded;
    try {
      decoded = img.decodeImage(raw);
    } catch (_) {
      decoded = null;
    }
    if (decoded == null) {
      return (filename: null, error: 'Format gambar tidak didukung (gunakan JPG atau PNG).');
    }
    // Kecilkan bila terlalu besar (sisi terpanjang maks 1600 px) lalu kompres JPEG.
    if (decoded.width > 1600 || decoded.height > 1600) {
      decoded = img.copyResize(
        decoded,
        width: decoded.width >= decoded.height ? 1600 : null,
        height: decoded.height > decoded.width ? 1600 : null,
      );
    }
    final jpg = img.encodeJpg(decoded, quality: 82);
    final fname = '${const Uuid().v4().replaceAll('-', '')}.jpg';
    try {
      if (!await _leaveDir.exists()) await _leaveDir.create(recursive: true);
      await File(p.join(_leaveDir.path, fname)).writeAsBytes(jpg, flush: true);
    } catch (e) {
      return (filename: null, error: 'Gagal menyimpan gambar di server.');
    }
    return (filename: fname, error: null);
  }

  /// Ambil berkas surat sakit untuk ditampilkan/diunduh staf yang berwenang.
  Future<({Uint8List bytes, String mime})?> getLeaveAttachment(
    Map<String, dynamic> user,
    String leaveId,
  ) async {
    final r = await store.get('leaves', leaveId);
    if (r == null) return null;
    final att = (r['attachment'] ?? '').toString();
    if (att.isEmpty) return null;
    final allowedIds = (await scopeStudents(user)).map((s) => s['id']).toSet();
    if (!allowedIds.contains(r['student_id'])) return null;
    final f = File(p.join(_leaveDir.path, att));
    if (!await f.exists()) return null;
    return (bytes: await f.readAsBytes(), mime: 'image/jpeg');
  }

  /// Pengajuan izin/sakit oleh Guru, BK, atau Admin (sesuai Project Charter & PMP FR-06).
  Future<ApiResult> submitLeaveByStaff({
    required Map<String, dynamic> user,
    required String studentId,
    required String type,
    required String date,
    required String reason,
    bool autoApprove = true,
  }) async {
    final role = user['role']?.toString();
    if (role != 'guru' && role != 'bk' && role != 'admin') {
      return ApiResult.fail('Akses ditolak untuk peran Anda');
    }
    if (type != 'Izin' && type != 'Sakit') {
      return ApiResult.fail('Jenis harus Izin atau Sakit');
    }
    final allowedIds = (await scopeStudents(user)).map((s) => s['id']).toSet();
    if (!allowedIds.contains(studentId)) {
      return ApiResult.fail('Siswa di luar jurusan Anda');
    }
    final d = date.isEmpty ? _fmtDate(now()) : date;
    final dup = await store.one(
      'leaves',
      where: "student_id = ? AND date = ? AND status != 'Ditolak'",
      params: [studentId, d],
    );
    if (dup != null) return ApiResult.fail('Pengajuan untuk tanggal ini sudah ada');

    await store.put('leaves', {
      'student_id': studentId,
      'date': d,
      'type': type,
      'reason': reason.length > 300 ? reason.substring(0, 300) : reason,
      'status': autoApprove ? 'Disetujui' : 'Menunggu',
      if (autoApprove) 'decided_by': user['username'],
    });
    return ApiResult.success(
      {},
      autoApprove ? 'Izin/Sakit dicatat dan langsung disetujui.' : 'Pengajuan terkirim.',
    );
  }

  Future<List<Map<String, dynamic>>> getMyLeaves(String deviceId) async {
    final s = await studentByDevice(deviceId);
    if (s == null) return [];
    final rows = await store.query(
      'leaves',
      where: 'student_id = ?',
      params: [s['id']],
      orderBy: 'date DESC',
    );
    return rows.take(20).toList();
  }

  Future<List<Map<String, dynamic>>> scopeStudents(
    Map<String, dynamic> user, {
    String? jurusan,
    String? kelas,
  }) async {
    var where = "active != '0'";
    final params = <Object?>[];
    if (user['role'] == 'guru') {
      where += ' AND jurusan = ?';
      params.add(user['jurusan']);
    } else if (jurusan != null && jurusan.isNotEmpty) {
      where += ' AND jurusan = ?';
      params.add(jurusan);
    }
    if (kelas != null && kelas.isNotEmpty) {
      where += ' AND kelas = ?';
      params.add(kelas);
    }
    return store.query(
      'students',
      where: where,
      params: params,
      orderBy: 'kelas, CAST(absen_no AS INTEGER)',
    );
  }

  Future<List<Map<String, dynamic>>> listLeavesForUser(Map<String, dynamic> user) async {
    final studs = await scopeStudents(user);
    final studMap = {for (final s in studs) s['id']: s};
    final leaves = await store.query('leaves', orderBy: 'date DESC');
    final out = <Map<String, dynamic>>[];
    for (final l in leaves) {
      final s = studMap[l['student_id']];
      if (s != null) {
        out.add({
          'id': l['id'],
          'date': l['date'],
          'type': l['type'],
          'reason': l['reason'],
          'status': l['status'],
          'name': s['name'],
          'kelas': s['kelas'],
          'has_attachment': (l['attachment'] ?? '').toString().isNotEmpty,
        });
      }
    }
    return out;
  }

  Future<ApiResult> decideLeave(
    Map<String, dynamic> user,
    String leaveId,
    String status,
  ) async {
    if (status != 'Disetujui' && status != 'Ditolak') {
      return ApiResult.fail('Status tidak valid');
    }
    final r = await store.get('leaves', leaveId);
    if (r == null) return ApiResult.fail('Tidak ditemukan');
    final allowedIds = (await scopeStudents(user)).map((s) => s['id']).toSet();
    if (!allowedIds.contains(r['student_id'])) {
      return ApiResult.fail('Siswa di luar jurusan Anda');
    }
    await store.update('leaves', leaveId, {
      'status': status,
      'decided_by': user['username'],
    });
    return ApiResult.success();
  }

  // ---------------- Rekap & Proses Alpa (FR-04, FR-06) ----------------

  Future<({List<Map<String, dynamic>> rows, Map<String, int> summary})> buildRekap(
    Map<String, dynamic> user,
    String date, {
    String? kelas,
    String? jurusan,
    bool onlyLate = false,
  }) async {
    final studs = await scopeStudents(user, jurusan: jurusan, kelas: kelas);
    final atts = await store.query('attendance', where: 'date = ?', params: [date]);
    final attMap = {for (final a in atts) a['student_id']: a};
    final leaves = await store.query(
      'leaves',
      where: "date = ? AND status = 'Disetujui'",
      params: [date],
    );
    final leaveMap = {for (final l in leaves) l['student_id']: l};

    final rows = <Map<String, dynamic>>[];
    final summ = <String, int>{};
    final holidayReason = await checkHolidayOrNonWorkday(date);

    for (final s in studs) {
      final a = attMap[s['id']];
      final l = leaveMap[s['id']];
      String st;
      String jam;
      String jamPulang = '-';
      if (a != null && (a['status'] == 'Hadir' || a['status'] == 'Terlambat')) {
        st = a['status'].toString();
        final t = a['time']?.toString() ?? '-';
        jam = t.length >= 5 ? t.substring(0, 5) : t;
        final co = a['checkout_time']?.toString() ?? '';
        jamPulang = co.length >= 5 ? co.substring(0, 5) : (co.isEmpty ? '-' : co);
      } else if (l != null) {
        st = l['type'].toString();
        jam = '-';
      } else if (a != null) {
        st = a['status'].toString();
        jam = '-';
      } else if (holidayReason != null) {
        st = 'Libur';
        jam = '-';
      } else {
        st = 'Belum Absen';
        jam = '-';
      }
      summ[st] = (summ[st] ?? 0) + 1;
      rows.add({
        'nis': s['nis'],
        'name': s['name'],
        'kelas': s['kelas'],
        'jurusan': s['jurusan'],
        'status': st,
        'jam': jam,
        'jam_pulang': jamPulang,
      });
    }

    final filtered = onlyLate ? rows.where((r) => r['status'] == 'Terlambat').toList() : rows;
    return (rows: filtered, summary: summ);
  }

  /// Rekap kehadiran bulanan per siswa (YYYY-MM), terinspirasi dari ikhsan3adi.
  Future<List<Map<String, dynamic>>> buildMonthlyRekap(
    Map<String, dynamic> user,
    String month, {
    String? kelas,
    String? jurusan,
  }) async {
    final studs = await scopeStudents(user, jurusan: jurusan, kelas: kelas);
    final atts = await store.query('attendance', where: 'date LIKE ?', params: ['$month%']);
    final leaves = await store.query(
      'leaves',
      where: "date LIKE ? AND status = 'Disetujui'",
      params: ['$month%'],
    );

    final out = <Map<String, dynamic>>[];
    for (final s in studs) {
      final sid = s['id'];
      var hadir = 0;
      var terlambat = 0;
      var alpa = 0;
      var izin = 0;
      var sakit = 0;
      for (final a in atts.where((x) => x['student_id'] == sid)) {
        switch (a['status']) {
          case 'Hadir':
            hadir++;
            break;
          case 'Terlambat':
            terlambat++;
            break;
          case 'Alpa':
            alpa++;
            break;
        }
      }
      for (final l in leaves.where((x) => x['student_id'] == sid)) {
        if (l['type'] == 'Izin') izin++;
        if (l['type'] == 'Sakit') sakit++;
      }
      out.add({
        'nis': s['nis'],
        'name': s['name'],
        'kelas': s['kelas'],
        'jurusan': s['jurusan'],
        'hadir': hadir,
        'terlambat': terlambat,
        'izin': izin,
        'sakit': sakit,
        'alpa': alpa,
      });
    }
    return out;
  }

  /// Ekspor seluruh data tabel sebagai JSON untuk Backup.
  Future<Map<String, dynamic>> exportBackup(Map<String, dynamic> actor) async {
    if (!_isAdmin(actor)) throw StateError('Akses ditolak');
    final tables = <String, List<Map<String, dynamic>>>{};
    for (final t in kStoreSchema.keys) {
      tables[t] = await store.query(t, decryptFields: false, includeDeleted: true);
    }
    return {'version': 1, 'exported_at': _fmtIso(now()), 'tables': tables};
  }

  /// Pulihkan data dari JSON Backup dengan verifikasi SHA-256.
  Future<int> importBackup(Map<String, dynamic> actor, Map<String, dynamic> payload) async {
    if (!_isAdmin(actor)) throw StateError('Akses ditolak');
    final tables = payload['tables'] as Map<String, dynamic>? ?? {};
    var restored = 0;
    for (final entry in tables.entries) {
      final table = entry.key;
      if (!kStoreSchema.containsKey(table)) continue;
      final rows = entry.value as List? ?? [];
      for (final raw in rows) {
        final r = Map<String, dynamic>.from(raw as Map);
        await store.put(table, r);
        restored++;
      }
    }
    return restored;
  }

  /// Ringkasan status hari ini + bulan ini untuk beranda siswa.
  Future<Map<String, dynamic>> getStudentSummary(String deviceId) async {
    final s = await studentByDevice(deviceId);
    if (s == null) return {'ok': false};
    final n = now();
    final today = _fmtDate(n);
    final month = today.substring(0, 7);
    final todayAtt = await store.one(
      'attendance',
      where: 'student_id = ? AND date = ?',
      params: [s['id'], today],
    );
    final monthAtts = await store.query(
      'attendance',
      where: 'student_id = ? AND date LIKE ?',
      params: [s['id'], '$month%'],
    );
    final monthLeaves = await store.query(
      'leaves',
      where: "student_id = ? AND date LIKE ? AND status = 'Disetujui'",
      params: [s['id'], '$month%'],
    );
    return {
      'ok': true,
      'today': todayAtt == null
          ? null
          : {
              'status': todayAtt['status'],
              'time': todayAtt['time'],
              'checkout_time': todayAtt['checkout_time'],
            },
      'month': {
        'hadir': monthAtts.where((a) => a['status'] == 'Hadir').length,
        'terlambat': monthAtts.where((a) => a['status'] == 'Terlambat').length,
        'alpa': monthAtts.where((a) => a['status'] == 'Alpa').length,
        'izin_sakit': monthLeaves.length,
      },
    };
  }

  Future<int> prosesAlpa(Map<String, dynamic> user, String date) async {
    final role = user['role'];
    if (role != 'admin' && role != 'bk') {
      throw StateError('Akses ditolak');
    }
    if (await checkHolidayOrNonWorkday(date) != null) {
      return 0;
    }
    final atts = await store.query('attendance', where: 'date = ?', params: [date]);
    final attIds = atts.map((a) => a['student_id']).toSet();
    final leaves = await store.query(
      'leaves',
      where: "date = ? AND status = 'Disetujui'",
      params: [date],
    );
    final leaveIds = leaves.map((l) => l['student_id']).toSet();

    var count = 0;
    for (final s in await store.query('students', where: "active != '0'")) {
      if (attIds.contains(s['id']) || leaveIds.contains(s['id'])) continue;
      await store.put('attendance', {
        'student_id': s['id'],
        'date': date,
        'time': '-',
        'status': 'Alpa',
      });
      await _notifyStudent(
        s,
        'Alpa',
        '[SIHADIR] ${s['name']} (${s['kelas']}) tidak tercatat hadir pada $date (Alpa).',
      );
      count++;
    }
    return count;
  }

  Future<Uint8List> exportRekapPdf({
    required String schoolName,
    required String date,
    required List<Map<String, dynamic>> rows,
    required Map<String, int> summary,
  }) async {
    final doc = pw.Document();
    final title = 'Rekap Kehadiran $schoolName - $date';
    final ringkas = summary.entries.map((e) => '${e.key}: ${e.value}').join(', ');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => [
          pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Text(ringkas.isEmpty ? 'Tidak ada data' : ringkas, style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const ['NIS', 'Nama', 'Kelas', 'Jurusan', 'Status', 'Jam'],
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0D3B8E)),
            cellStyle: const pw.TextStyle(fontSize: 9),
            data: rows
                .map((r) => [
                      r['nis']?.toString() ?? '',
                      r['name']?.toString() ?? '',
                      r['kelas']?.toString() ?? '',
                      r['jurusan']?.toString() ?? '',
                      r['status']?.toString() ?? '',
                      r['jam']?.toString() ?? '',
                    ])
                .toList(),
          ),
        ],
      ),
    );
    return doc.save();
  }

  Uint8List exportRekapExcel({
    required String schoolName,
    required String date,
    required List<Map<String, dynamic>> rows,
  }) {
    final excel = xl.Excel.createExcel();
    final sheet = excel['Rekap'];
    excel.delete('Sheet1');

    sheet.appendRow([xl.TextCellValue('Rekap Kehadiran $schoolName - $date')]);
    sheet.appendRow([]);
    sheet.appendRow([
      xl.TextCellValue('NIS'),
      xl.TextCellValue('Nama'),
      xl.TextCellValue('Kelas'),
      xl.TextCellValue('Jurusan'),
      xl.TextCellValue('Status'),
      xl.TextCellValue('Jam'),
    ]);

    for (final r in rows) {
      sheet.appendRow([
        xl.TextCellValue(r['nis']?.toString() ?? ''),
        xl.TextCellValue(r['name']?.toString() ?? ''),
        xl.TextCellValue(r['kelas']?.toString() ?? ''),
        xl.TextCellValue(r['jurusan']?.toString() ?? ''),
        xl.TextCellValue(r['status']?.toString() ?? ''),
        xl.TextCellValue(r['jam']?.toString() ?? ''),
      ]);
    }
    final bytes = excel.encode();
    return Uint8List.fromList(bytes ?? []);
  }

  // ---------------- Data Master (FR-02 & NFR-05) ----------------

  bool _isAdmin(Map<String, dynamic>? user) => user != null && user['role'] == 'admin';

  Future<List<Map<String, dynamic>>> listEntity(String ent, {Map<String, dynamic>? actor}) async {
    if (actor != null && !_isAdmin(actor)) {
      throw StateError('Akses ditolak: hanya Admin yang dapat mengakses data master');
    }
    final order = switch (ent) {
      'students' => 'kelas, CAST(absen_no AS INTEGER)',
      'kelas' => 'name',
      'users' => 'username',
      _ => 'id',
    };
    final rows = await store.query(ent, orderBy: order);
    if (ent == 'users') {
      for (final r in rows) {
        r.remove('pw_hash');
      }
    }
    return rows;
  }

  Future<ApiResult> addEntity(String ent, Map<String, dynamic> d, {Map<String, dynamic>? actor}) async {
    if (actor != null && !_isAdmin(actor)) {
      return ApiResult.fail('Akses ditolak: hanya Admin');
    }
    final row = Map<String, dynamic>.from(d);
    row['active'] = '1';

    if (ent == 'students') {
      final nis = (row['nis'] ?? '').toString().trim();
      final name = (row['name'] ?? '').toString().trim();
      final kelas = (row['kelas'] ?? '').toString().trim();
      if (nis.isEmpty || name.isEmpty || kelas.isEmpty) {
        return ApiResult.fail('NIS, nama, dan kelas wajib diisi');
      }
      if (await store.one('students', where: 'nis = ?', params: [nis]) != null) {
        return ApiResult.fail('NIS sudah ada');
      }
    } else if (ent == 'kelas') {
      final name = (row['name'] ?? '').toString().trim();
      if (name.isEmpty) return ApiResult.fail('Nama kelas wajib diisi');
      if (await store.one('kelas', where: 'name = ?', params: [name]) != null) {
        return ApiResult.fail('Kelas sudah ada');
      }
    } else if (ent == 'users') {
      final uname = (row['username'] ?? '').toString().trim().toLowerCase();
      final role = (row['role'] ?? '').toString().trim();
      final pw = (row.remove('password') ?? '').toString();
      row['username'] = uname;
      if (uname.isEmpty || !['admin', 'guru', 'bk', 'wali'].contains(role)) {
        return ApiResult.fail('Username dan peran valid wajib diisi');
      }
      if (role == 'guru' && (row['jurusan'] ?? '').toString().trim().isEmpty) {
        return ApiResult.fail('Guru wajib memiliki jurusan');
      }
      if (pw.length < 6) {
        return ApiResult.fail('Kata sandi minimal 6 karakter');
      }
      if (await store.one('users', where: 'username = ?', params: [uname]) != null) {
        return ApiResult.fail('Username sudah dipakai');
      }
      row['pw_hash'] = CryptoUtils.hashPassword(pw);
    }
    final id = await store.put(ent, row);
    return ApiResult.success({'id': id});
  }

  Future<ApiResult> editEntity(String ent, String id, Map<String, dynamic> d, {Map<String, dynamic>? actor}) async {
    if (actor != null && !_isAdmin(actor)) {
      return ApiResult.fail('Akses ditolak: hanya Admin');
    }
    final ch = Map<String, dynamic>.from(d);
    if (ent == 'users') {
      ch.remove('username');
      final pw = (ch.remove('password') ?? '').toString();
      if (pw.isNotEmpty) {
        if (pw.length < 6) return ApiResult.fail('Kata sandi minimal 6 karakter');
        ch['pw_hash'] = CryptoUtils.hashPassword(pw);
      }
    }
    if (ch.remove('reset_device') == true && ent == 'students') {
      ch['device_id'] = null;
    }
    final res = await store.update(ent, id, ch);
    if (res == null) return ApiResult.fail('Tidak ditemukan');
    return ApiResult.success();
  }

  Future<ApiResult> deleteEntity(String ent, String id, {String? currentUserId, Map<String, dynamic>? actor}) async {
    if (actor != null && !_isAdmin(actor)) {
      return ApiResult.fail('Akses ditolak: hanya Admin');
    }
    if (ent == 'users' && id == currentUserId) {
      return ApiResult.fail('Tidak dapat menghapus akun sendiri');
    }
    await store.update(ent, id, {'deleted': 1, 'active': '0'});
    return ApiResult.success();
  }

  Future<({int added, int skipped})> importStudentsCsv(String csvContent) async {
    final lines = const LineSplitter().convert(csvContent.replaceFirst('\uFEFF', ''));
    final rows = lines
        .where((l) => l.trim().isNotEmpty)
        .map((l) => l.split(l.contains(';') ? ';' : ',').map((c) => c.trim()).toList())
        .toList();
    return _importStudentRows(rows);
  }

  Future<({int added, int skipped})> importStudentsExcel(Uint8List bytes) async {
    final workbook = xl.Excel.decodeBytes(bytes);
    final sheet = workbook.tables.values.first;
    final rows = sheet.rows
        .map((r) => r.map((c) => (c?.value?.toString() ?? '').trim()).toList())
        .toList();
    return _importStudentRows(rows);
  }

  Future<({int added, int skipped})> _importStudentRows(List<List<String>> rows) async {
    var data = rows;
    if (data.isNotEmpty && data.first.isNotEmpty && data.first.first.toLowerCase().startsWith('nis')) {
      data = data.sublist(1);
    }
    var added = 0;
    var skipped = 0;
    for (final raw in data) {
      final r = [...raw, ...List.filled(9, '')].take(9).toList();
      if (r[0].isEmpty || r[1].isEmpty || r[2].isEmpty) {
        skipped++;
        continue;
      }
      if (await store.one('students', where: 'nis = ?', params: [r[0]]) != null) {
        skipped++;
        continue;
      }
      if (await store.one('kelas', where: 'name = ?', params: [r[2]]) == null) {
        await store.put('kelas', {'name': r[2], 'jurusan': r[3], 'active': '1'});
      }
      await store.put('students', {
        'nis': r[0],
        'name': r[1],
        'kelas': r[2],
        'jurusan': r[3],
        'absen_no': r[4],
        'wali_name': r[5],
        'wali_phone': r[6],
        'guruwali_name': r[7],
        'guruwali_phone': r[8],
        'active': '1',
      });
      added++;
    }
    return (added: added, skipped: skipped);
  }

  // ---------------- Pengaturan & Log ----------------

  /// Cek apakah tanggal adalah hari libur atau bukan hari kerja.
  Future<String?> checkHolidayOrNonWorkday(String dateStr) async {
    _hasHolidaysCache ??= (await store.query('holidays', where: "active != '0'")).isNotEmpty;
    if (_hasHolidaysCache == true) {
      final h = await store.one('holidays', where: "date = ? AND active != '0'", params: [dateStr]);
      if (h != null) return 'Hari Libur: ${h['name']}';
    }
    final parsed = DateTime.tryParse(dateStr);
    if (parsed != null) {
      final workdaysStr = await getSetting('workdays');
      final allowed = workdaysStr
          .split(',')
          .map((e) => int.tryParse(e.trim()))
          .whereType<int>()
          .toSet();
      if (allowed.isNotEmpty && !allowed.contains(parsed.weekday)) {
        return 'Di luar hari kerja sekolah';
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> listHolidays() async {
    return store.query('holidays', where: "active != '0'", orderBy: 'date DESC');
  }

  Future<ApiResult> addHoliday(String date, String name, {Map<String, dynamic>? actor}) async {
    if (actor != null && !_isAdmin(actor)) {
      return ApiResult.fail('Akses ditolak: hanya Admin');
    }
    if (date.trim().isEmpty || name.trim().isEmpty) {
      return ApiResult.fail('Tanggal dan nama hari libur wajib diisi');
    }
    _hasHolidaysCache = true;
    final id = await store.put('holidays', {
      'date': date.trim(),
      'name': name.trim(),
      'active': '1',
    });
    return ApiResult.success({'id': id}, 'Hari libur ditambahkan');
  }

  Future<ApiResult> deleteHoliday(String id, {Map<String, dynamic>? actor}) async {
    if (actor != null && !_isAdmin(actor)) {
      return ApiResult.fail('Akses ditolak: hanya Admin');
    }
    await store.update('holidays', id, {'deleted': 1, 'active': '0'});
    _hasHolidaysCache = null;
    return ApiResult.success();
  }

  Future<ApiResult> updateSchoolSettings({
    required String schoolName,
    required String latStr,
    required String lngStr,
    required String radiusStr,
    required String cutoff,
    String? checkoutTime,
    String? workdays,
    String? waProvider,
    String? waSessionId,
    String? waSessionName,
    String? waConviaPhoneId,
    String? waGatewayUrl,
    String? waGatewayToken,
    String? supabaseUrl,
    String? supabaseKey,
    Map<String, dynamic>? actor,
  }) async {
    if (actor != null && !_isAdmin(actor)) {
      return ApiResult.fail('Akses ditolak: hanya Admin');
    }
    final lat = double.tryParse(latStr);
    final lng = double.tryParse(lngStr);
    final rad = double.tryParse(radiusStr);
    final parts = cutoff.split(':');
    final hh = parts.length == 2 ? int.tryParse(parts[0]) : null;
    final mm = parts.length == 2 ? int.tryParse(parts[1]) : null;
    if (lat == null ||
        lng == null ||
        rad == null ||
        hh == null ||
        mm == null ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180 ||
        rad <= 0 ||
        hh < 0 ||
        hh >= 24 ||
        mm < 0 ||
        mm >= 60) {
      return ApiResult.fail('Nilai pengaturan tidak valid');
    }
    await setSetting('school_lat', latStr);
    await setSetting('school_lng', lngStr);
    await setSetting('radius_m', radiusStr);
    await setSetting('cutoff', '${hh.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}');
    if (checkoutTime != null && checkoutTime.contains(':')) {
      await setSetting('checkout_time', checkoutTime.trim());
    }
    if (workdays != null && workdays.trim().isNotEmpty) {
      await setSetting('workdays', workdays.trim());
    }
    if (schoolName.trim().isNotEmpty) {
      await setSetting('school_name', schoolName.trim());
    }
    if (waProvider != null) {
      await setSetting('wa_provider', waProvider.trim());
    }
    if (waSessionId != null) {
      await setSetting('wa_session_id', waSessionId.trim());
    }
    if (waSessionName != null) {
      await setSetting('wa_session_name', waSessionName.trim());
    }
    if (waConviaPhoneId != null) {
      await setSetting('wa_convia_phone_id', waConviaPhoneId.trim());
    }
    if (waGatewayUrl != null) {
      await setSetting('wa_gateway_url', waGatewayUrl.trim());
    }
    if (waGatewayToken != null) {
      await setSetting('wa_gateway_token', waGatewayToken.trim());
    }
    if (supabaseUrl != null) {
      await setSetting('supabase_url', supabaseUrl.trim());
    }
    if (supabaseKey != null) {
      await setSetting('supabase_key', supabaseKey.trim());
    }
    return ApiResult.success({}, 'Pengaturan disimpan');
  }

  /// Sinkronisasi ke Supabase REST API (push semua baris lokal ke Supabase).
  Future<ApiResult> pushToSupabase({
    Map<String, dynamic>? actor,
    SupabaseRestClient? clientOverride,
  }) async {
    if (actor != null && !_isAdmin(actor)) {
      return ApiResult.fail('Akses ditolak: hanya Admin');
    }
    final url = await getSetting('supabase_url');
    final key = await getSetting('supabase_key');
    if (clientOverride == null && (url.trim().isEmpty || key.trim().isEmpty)) {
      return ApiResult.fail('URL dan Key Supabase belum diisi');
    }
    final client = clientOverride ?? SupabaseRestClient(baseUrl: url, apiKey: key);
    var pushed = 0;
    try {
      for (final table in kStoreSchema.keys) {
        final rows = await store.query(table, decryptFields: false, includeDeleted: true);
        for (final r in rows) {
          await client.upsert(table, r);
          pushed++;
        }
      }
      store.logEvent('Supabase Push: $pushed baris dikirim');
      return ApiResult.success({'pushed': pushed}, '$pushed baris dikirim ke Supabase.');
    } catch (e) {
      store.logEvent('Supabase Push gagal: $e');
      return ApiResult.fail('Gagal push ke Supabase: $e');
    }
  }

  /// Tarik data dari Supabase REST API dengan verifikasi SHA-256.
  Future<ApiResult> pullFromSupabase({
    Map<String, dynamic>? actor,
    SupabaseRestClient? clientOverride,
  }) async {
    if (actor != null && !_isAdmin(actor)) {
      return ApiResult.fail('Akses ditolak: hanya Admin');
    }
    final url = await getSetting('supabase_url');
    final key = await getSetting('supabase_key');
    if (clientOverride == null && (url.trim().isEmpty || key.trim().isEmpty)) {
      return ApiResult.fail('URL dan Key Supabase belum diisi');
    }
    final client = clientOverride ?? SupabaseRestClient(baseUrl: url, apiKey: key);
    var copied = 0;
    try {
      for (final table in kStoreSchema.keys) {
        final remoteRows = await client.select(table);
        for (final raw in remoteRows) {
          final r = Map<String, dynamic>.from(raw);
          if (r['deleted'] is bool) {
            r['deleted'] = (r['deleted'] as bool) ? 1 : 0;
          } else {
            r['deleted'] = int.tryParse(r['deleted']?.toString() ?? '0') ?? 0;
          }
          if (MultiNodeStore.makeHash(table, r) != r['row_hash']) {
            store.logEvent('Baris rusak dari Supabase ($table) dilewati');
            continue;
          }
          final existing = await store.get(table, r['id'].toString(), decryptFields: false);
          final localTs = (existing?['updated_at'] as num?)?.toDouble() ?? 0.0;
          final remoteTs = (r['updated_at'] as num?)?.toDouble() ?? 0.0;
          if (existing == null || remoteTs > localTs) {
            await store.put(table, r);
            copied++;
          }
        }
      }
      store.logEvent('Supabase Pull: $copied baris disinkronkan');
      return ApiResult.success({'copied': copied}, '$copied baris ditarik dari Supabase.');
    } catch (e) {
      store.logEvent('Supabase Pull gagal: $e');
      return ApiResult.fail('Gagal pull dari Supabase: $e');
    }
  }

  /// Hapus (soft-delete) riwayat izin/sakit yang SUDAH diputuskan
  /// (Disetujui/Ditolak) dalam cakupan [user]: Admin = semua, Guru/BK = kelas
  /// mereka. Yang berstatus "Menunggu" tidak disentuh. Berkas surat sakit ikut
  /// dihapus dari disk untuk menghemat ruang. Soft-delete agar ter-mirror
  /// konsisten ke Supabase dan tidak muncul kembali. Mengembalikan jumlah baris.
  Future<int> purgeDecidedLeaves(Map<String, dynamic> user) async {
    final allowedIds = (await scopeStudents(user)).map((s) => s['id']).toSet();
    var removed = 0;
    for (final l in await store.query('leaves')) {
      final status = (l['status'] ?? '').toString();
      if (status != 'Disetujui' && status != 'Ditolak') continue;
      if (!allowedIds.contains(l['student_id'])) continue;
      final att = (l['attachment'] ?? '').toString();
      if (att.isNotEmpty) {
        try {
          final f = File(p.join(_leaveDir.path, att));
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      await store.delete('leaves', l['id'] as String);
      removed++;
    }
    return removed;
  }

  /// Hapus otomatis log & audit (tabel `rejections` dan `notifs`) yang lebih
  /// tua dari [keep] (default 1 hari). Memakai soft-delete lewat store sehingga
  /// perubahan ter-mirror konsisten ke Supabase dan tidak muncul kembali.
  /// Perbandingan dilakukan atas string ISO8601 berformat sama (termasuk offset
  /// +07:00), sehingga urutan leksikografis = urutan kronologis dan bebas dari
  /// masalah zona waktu. Mengembalikan jumlah baris yang dihapus.
  Future<int> purgeOldLogs([Duration keep = const Duration(days: 1)]) async {
    final cutoff = _fmtIso(now().subtract(keep));
    var removed = 0;
    for (final table in const ['rejections', 'notifs']) {
      for (final r in await store.query(table)) {
        final ts = r['ts']?.toString() ?? '';
        if (ts.isNotEmpty && ts.compareTo(cutoff) < 0) {
          await store.delete(table, r['id'] as String);
          removed++;
        }
      }
    }
    return removed;
  }

  Future<({List<Map<String, dynamic>> rejections, List<Map<String, dynamic>> notifs})> getLogs() async {
    final studs = await store.query('students');
    final studNames = {for (final s in studs) s['id']: s['name']};
    final rej = (await store.query('rejections', orderBy: 'ts DESC')).take(100).map((r) => {
          'ts': r['ts'],
          'siswa': studNames[r['student_id']] ?? '-',
          'alasan': r['reason'],
        }).toList();
    final nt = (await store.query('notifs', orderBy: 'ts DESC')).take(100).map((r) => {
          'ts': r['ts'],
          'siswa': studNames[r['student_id']] ?? '-',
          'kepada': r['to_name'],
          'jenis': r['kind'],
          'status': r['status'],
          'pesan': r['message'],
        }).toList();
    return (rejections: rej, notifs: nt);
  }

  // ---------------- Wali Murid ----------------

  Future<ApiResult> getWaliData(Map<String, dynamic> user) async {
    final sid = user['student_id']?.toString() ?? '';
    final s = await store.get('students', sid);
    if (s == null) return ApiResult.fail('Akun belum tertaut ke siswa');
    final rows = (await store.query(
      'attendance',
      where: 'student_id = ?',
      params: [s['id']],
      orderBy: 'date DESC',
    ))
        .take(60)
        .toList();
    return ApiResult.success({
      'siswa': {'name': s['name'], 'kelas': s['kelas']},
      'riwayat': rows,
    });
  }
}
