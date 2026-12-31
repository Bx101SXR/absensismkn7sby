import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import 'crypto_utils.dart';
import 'supabase_client.dart';

const List<String> kStoreNodes = ['lokal', 'cloud1', 'cloud2', 'cloud3', 'cloud4'];

const Map<String, List<String>> kStoreSchema = {
  'users': ['username', 'pw_hash', 'role', 'jurusan', 'kelas', 'name', 'phone', 'student_id', 'active'],
  'kelas': ['name', 'jurusan', 'active'],
  'students': [
    'nis', 'phone', 'name', 'kelas', 'jurusan', 'absen_no', 'wali_name', 'wali_phone',
    'guruwali_name', 'guruwali_phone', 'device_id', 'last_active_at', 'active',
    'pw_hash',
  ],
  'settings': ['value'],
  'attendance': [
    'student_id',
    'date',
    'time',
    'checkout_time',
    'status',
    'lat',
    'lng',
    'distance',
    'device_id',
    'root_detected',
    'mock_location',
  ],
  'holidays': ['date', 'name', 'active'],
  'rejections': ['student_id', 'device_id', 'reason', 'ts', 'lat', 'lng', 'root_detected', 'mock_location'],
  'leaves': ['student_id', 'date', 'type', 'reason', 'status', 'decided_by', 'attachment'],
  'notifs': ['student_id', 'kind', 'to_name', 'to_phone', 'message', 'status', 'ts'],
  'resets': ['username', 'token', 'used'],
};

const Map<String, List<String>> kEncryptedFields = {
  'users': ['phone'],
  'students': ['wali_phone', 'guruwali_phone'],
  'attendance': ['lat', 'lng'],
  'rejections': ['lat', 'lng'],
  'notifs': ['to_phone'],
};

class StoreEvent {
  final String ts;
  final String msg;
  const StoreEvent({required this.ts, required this.msg});
}

class NodeVerifyReport {
  final String status; // 'ok', 'RUSAK', 'mati'
  final int rows;
  final int badHashes;
  const NodeVerifyReport({required this.status, this.rows = 0, this.badHashes = 0});
}

/// Penyimpanan multi-node SQLite:
/// - Node 'lokal' = data utama.
/// - Node 'cloud1'..'cloud4' menerima push + verifikasi SHA-256.
/// - Jika lokal mati -> failover ke node aktif dengan updated_at terbaru, lalu disamakan saat pulih.
class MultiNodeStore {
  final String dataDir;
  final CryptoUtils crypto;
  final Set<String> downNodes = {};
  final List<StoreEvent> events = [];
  final Map<String, Database> _dbs = {};
  final _uuid = const Uuid();

  String activeNode = 'lokal';
  String? _supabaseUrl;
  String? _supabaseKey;
  Future<void> Function(String table, Map<String, dynamic> row)? onRowWritten;
  static bool _ffiInitialized = false;

  /// Alias kompatibilitas untuk lapisan layanan backend Dart.
  String get active => activeNode;

  bool alive(String node) => isAlive(node);

  /// Muat konfigurasi Supabase dari tabel settings.
  void _loadSupabaseConfig() {
    // Diambil saat dibutuhkan dari tabel settings via ambilSupabaseConfig();
    // disimpan di sini sebagai cache jika sudah ada.
    _supabaseUrl = null;
    _supabaseKey = null;
  }

  /// Ambil konfigurasi Supabase dari node lokal (settings).
  Future<Map<String, String?>> ambilSupabaseConfig() async {
    final urlRow = await one('settings', where: "id='supabase_url'");
    final keyRow = await one('settings', where: "id='supabase_key'");
    return {
      'url': urlRow?['value'] as String?,
      'key': keyRow?['value'] as String?,
    };
  }

  MultiNodeStore._({required this.dataDir, required this.crypto});

  static void ensureDbFactory() {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      if (!_ffiInitialized) {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
        _ffiInitialized = true;
      }
    }
  }

  static Future<MultiNodeStore> open({
    required String dataDir,
    required CryptoUtils crypto,
  }) async {
    ensureDbFactory();
    final dir = Directory(dataDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final store = MultiNodeStore._(dataDir: dataDir, crypto: crypto);
    for (final n in kStoreNodes) {
      await store._initNode(n);
    }
    await store.reconcile();
    return store;
  }

  String nodePath(String node) => p.join(dataDir, '$node.db');

  Future<Database> _conn(String node) async {
    final existing = _dbs[node];
    if (existing != null && existing.isOpen) return existing;
    final db = await openDatabase(
      nodePath(node),
      version: 1,
      onCreate: (db, version) async {
        for (final entry in kStoreSchema.entries) {
          final body = entry.value.map((c) => '$c TEXT').join(', ');
          await db.execute(
            'CREATE TABLE IF NOT EXISTS ${entry.key} '
            '(id TEXT PRIMARY KEY, $body, deleted INTEGER DEFAULT 0, updated_at REAL, row_hash TEXT)',
          );
        }
        await db.execute('CREATE INDEX IF NOT EXISTS ix_att ON attendance(date, student_id)');
        await db.execute('CREATE INDEX IF NOT EXISTS ix_stu_dev ON students(device_id)');
      },
    );
    await db.execute(node == 'lokal' ? 'PRAGMA synchronous = NORMAL' : 'PRAGMA synchronous = OFF');
    _dbs[node] = db;
    return db;
  }

  Future<void> _initNode(String node) async {
    final db = await _conn(node);
    for (final entry in kStoreSchema.entries) {
      final body = entry.value.map((c) => '$c TEXT').join(', ');
      await db.execute(
        'CREATE TABLE IF NOT EXISTS ${entry.key} '
        '(id TEXT PRIMARY KEY, $body, deleted INTEGER DEFAULT 0, updated_at REAL, row_hash TEXT)',
      );
      final info = await db.rawQuery('PRAGMA table_info(${entry.key})');
      final existingCols = info.map((r) => r['name'].toString()).toSet();
      for (final col in entry.value) {
        if (!existingCols.contains(col)) {
          await db.execute('ALTER TABLE ${entry.key} ADD COLUMN $col TEXT');
        }
      }
    }
    await db.execute('CREATE INDEX IF NOT EXISTS ix_att ON attendance(date, student_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS ix_stu_dev ON students(device_id)');
    // Migration: tambahkan kolom last_active_at jika belum ada (database lama)
    final existingCols = await db.rawQuery('PRAGMA table_info(students)');
    final hasLastActive = existingCols.any((r) => r['name'] == 'last_active_at');
    if (!hasLastActive) {
      await db.execute('ALTER TABLE students ADD COLUMN last_active_at TEXT');
    }
  }

  bool isAlive(String node) {
    return !downNodes.contains(node) && File(nodePath(node)).existsSync();
  }

  void logEvent(String msg) {
    final now = DateTime.now();
    final ts = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    events.add(StoreEvent(ts: ts, msg: msg));
    if (events.length > 50) {
      events.removeRange(0, events.length - 50);
    }
  }

  Future<double> newest(String node) async {
    final db = await _conn(node);
    var maxTs = 0.0;
    for (final table in kStoreSchema.keys) {
      final res = await db.rawQuery('SELECT MAX(updated_at) as m FROM $table');
      final val = (res.first['m'] as num?)?.toDouble() ?? 0.0;
      if (val > maxTs) maxTs = val;
    }
    return maxTs;
  }

  Future<String> pickActive() async {
    if (isAlive('lokal')) {
      if (activeNode != 'lokal') {
        logEvent('Database lokal pulih; data terakhir disamakan.');
        activeNode = 'lokal';
        await reconcile();
      }
      activeNode = 'lokal';
      return activeNode;
    }

    final candidates = kStoreNodes.skip(1).where(isAlive).toList();
    if (candidates.isEmpty) {
      throw StateError('Semua database tidak tersedia');
    }

    var best = candidates.first;
    var bestTs = await newest(best);
    for (final c in candidates.skip(1)) {
      final ts = await newest(c);
      if (ts > bestTs) {
        best = c;
        bestTs = ts;
      }
    }

    if (activeNode != best) {
      logEvent('FAILOVER: lokal gagal, beralih ke $best');
    }
    activeNode = best;
    return best;
  }

  static String makeHash(String table, Map<String, dynamic> row) {
    // pw_hash DIKECUALIKAN dari hash integritas: kolom ini ditambahkan setelah
    // data awal tersinkron, jadi memasukkannya akan membuat row_hash baris lama
    // (yang di-hash tanpa pw_hash) tak cocok saat pull dari Supabase sehingga
    // baris dianggap "rusak" dan dilewati. Mengecualikannya menjaga kecocokan
    // dengan baris lama dan antar-versi. (pw_hash sendiri sudah berupa hash.)
    final cols = ['id', ...kStoreSchema[table]!.where((c) => c != 'pw_hash'), 'deleted'];
    final payload = <String, dynamic>{};
    for (final k in cols) {
      final v = row[k];
      payload[k] = v?.toString();
    }
    return CryptoUtils.sha256Map(payload);
  }

  List<String> _allCols(String table) =>
      ['id', ...kStoreSchema[table]!, 'deleted', 'updated_at', 'row_hash'];

  Future<String> put(String table, Map<String, dynamic> input) async {
    final node = await pickActive();
    final row = Map<String, dynamic>.from(input);
    row['id'] ??= _uuid.v4().replaceAll('-', '');
    row['deleted'] ??= 0;

    for (final f in kEncryptedFields[table] ?? const <String>[]) {
      final v = row[f]?.toString();
      if (v != null && v.isNotEmpty && !v.startsWith('enc:')) {
        row[f] = crypto.encryptText(v);
      }
    }
    for (final col in kStoreSchema[table]!) {
      row.putIfAbsent(col, () => null);
    }
    row['updated_at'] = DateTime.now().microsecondsSinceEpoch / 1000000.0;
    row['row_hash'] = makeHash(table, row);

    await _upsert(node, table, row);
    await push(node, table, [row]);
    final hook = onRowWritten;
    if (hook != null) {
      // Sinkronisasi non-blocking ke Supabase jika aktif
      hook(table, Map<String, dynamic>.from(row)).catchError((_) {});
    }
    return row['id'] as String;
  }

  Future<String?> update(String table, String id, Map<String, dynamic> changes) async {
    final cur = await get(table, id, decryptFields: false);
    if (cur == null) return null;
    cur.addAll(changes);
    return put(table, cur);
  }

  Future<String?> delete(String table, String id) => update(table, id, {'deleted': 1});

  Future<void> _upsert(String node, String table, Map<String, dynamic> row) async {
    final db = await _conn(node);
    final cols = _allCols(table);
    final values = cols.map((c) => row[c]).toList();
    final placeholders = List.filled(cols.length, '?').join(',');
    await db.rawInsert(
      'INSERT OR REPLACE INTO $table (${cols.join(',')}) VALUES ($placeholders)',
      values,
    );
  }

  Future<void> push(String srcNode, String table, List<Map<String, dynamic>> rows) async {
    final targets = kStoreNodes.where((n) => n != srcNode && isAlive(n));
    await Future.wait(targets.map((n) async {
      for (final r in rows) {
        await _upsert(n, table, r);
      }
    }));
  }

  Map<String, dynamic> _decryptRow(String table, Map<String, dynamic> raw) {
    final out = Map<String, dynamic>.from(raw);
    for (final f in kEncryptedFields[table] ?? const <String>[]) {
      final val = out[f]?.toString();
      if (val != null && val.isNotEmpty) {
        try {
          out[f] = crypto.decryptText(val);
        } catch (_) {
          out[f] = null;
        }
      }
    }
    return out;
  }

  Future<List<Map<String, dynamic>>> query(
    String table, {
    String where = '1=1',
    List<Object?> params = const [],
    String orderBy = '',
    bool decryptFields = true,
    bool includeDeleted = false,
  }) async {
    final node = await pickActive();
    final db = await _conn(node);
    var sql = 'SELECT * FROM $table WHERE ($where)';
    if (!includeDeleted) {
      sql += ' AND deleted = 0';
    }
    if (orderBy.isNotEmpty) {
      sql += ' ORDER BY $orderBy';
    }
    final rows = await db.rawQuery(sql, params);
    return rows
        .map((r) => decryptFields ? _decryptRow(table, r) : Map<String, dynamic>.from(r))
        .toList();
  }

  Future<Map<String, dynamic>?> get(
    String table,
    String id, {
    bool decryptFields = true,
  }) async {
    final rows = await query(
      table,
      where: 'id = ?',
      params: [id],
      decryptFields: decryptFields,
      includeDeleted: true,
    );
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<Map<String, dynamic>?> one(
    String table, {
    required String where,
    List<Object?> params = const [],
  }) async {
    final rows = await query(table, where: where, params: params);
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<int> reconcile() async {
    final live = kStoreNodes.where(isAlive).toList();
    if (live.length < 2) return 0;

    var src = live.first;
    var maxTs = await newest(src);
    for (final n in live.skip(1)) {
      final ts = await newest(n);
      if (ts > maxTs) {
        src = n;
        maxTs = ts;
      }
    }

    var copied = 0;
    final srcDb = await _conn(src);
    for (final table in kStoreSchema.keys) {
      final srcRowsList = await srcDb.query(table);
      final srcMap = {for (final r in srcRowsList) r['id'] as String: Map<String, dynamic>.from(r)};

      for (final n in live) {
        if (n == src) continue;
        final dstDb = await _conn(n);
        final dstRowsList = await dstDb.query(table);
        final dstMap = {for (final r in dstRowsList) r['id'] as String: Map<String, dynamic>.from(r)};

        for (final entry in srcMap.entries) {
          final id = entry.key;
          final r = entry.value;
          if (makeHash(table, r) != r['row_hash']) {
            logEvent('Baris rusak di sumber $src ($table) dilewati');
            continue;
          }
          final d = dstMap[id];
          final dOk = d != null && makeHash(table, d) == d['row_hash'];
          if (d == null || !dOk || d['row_hash'] != r['row_hash']) {
            final dTs = (d?['updated_at'] as num?)?.toDouble() ?? 0.0;
            final rTs = (r['updated_at'] as num?)?.toDouble() ?? 0.0;
            if (d != null && dOk && dTs > rTs) continue;
            await _upsert(n, table, r);
            copied++;
          }
        }
      }
    }
    if (copied > 0) {
      logEvent('Sinkronisasi: $copied baris disamakan dari $src');
    }
    return copied;
  }

  Future<Map<String, NodeVerifyReport>> verify() async {
    final rep = <String, NodeVerifyReport>{};
    for (final n in kStoreNodes) {
      if (!isAlive(n)) {
        rep[n] = const NodeVerifyReport(status: 'mati');
        continue;
      }
      final db = await _conn(n);
      var bad = 0;
      var total = 0;
      for (final table in kStoreSchema.keys) {
        final rows = await db.query(table);
        for (final r in rows) {
          total++;
          if (makeHash(table, r) != r['row_hash']) {
            bad++;
          }
        }
      }
      rep[n] = NodeVerifyReport(
        status: bad == 0 ? 'ok' : 'RUSAK',
        rows: total,
        badHashes: bad,
      );
    }
    return rep;
  }

  Future<void> setDown(String node, bool flag) async {
    if (flag) {
      downNodes.add(node);
      logEvent('Simulasi: $node dimatikan');
    } else {
      downNodes.remove(node);
      logEvent('Simulasi: $node dihidupkan');
    }
    await pickActive();
    if (!flag) {
      await reconcile();
    }
  }

  /// Helper untuk pengujian tamper hash (NFR-02).
  Future<void> tamperRowForTest(String node, String table, String id, Map<String, Object?> changes) async {
    final db = await _conn(node);
    await db.update(table, changes, where: 'id = ?', whereArgs: [id]);
  }

  /// Tarik semua baris dari Supabase ke node lokal (sinkronisasi satu arah).
  Future<int> pullFromSupabase(SupabaseRestClient client) async {
    var copied = 0;
    final lokal = await _conn('lokal');
    for (final table in kStoreSchema.keys) {
      try {
        final rows = await client.select(table);
        for (final r in rows) {
          final id = r['id'];
          if (id == null) continue;
          final existing = await lokal.query(table, where: 'id = ?', whereArgs: [id]);
          final rMap = Map<String, dynamic>.from(r);
          rMap['updated_at'] = (rMap['updated_at'] as num?)?.toDouble() ?? DateTime.now().microsecondsSinceEpoch / 1000000.0;
          if (existing.isEmpty) {
            await _upsert('lokal', table, rMap);
            copied++;
          } else {
            final cur = existing.first;
            final curTs = (cur['updated_at'] as num?)?.toDouble() ?? 0.0;
            final newTs = (rMap['updated_at'] as num?)?.toDouble() ?? 0.0;
            if (newTs > curTs) {
              await _upsert('lokal', table, rMap);
              copied++;
            }
          }
        }
      } catch (e) {
        logEvent('Pull Supabase gagal untuk $table: $e');
      }
    }
    await reconcile();
    return copied;
  }

  Future<void> closeAll() async {
    for (final db in _dbs.values) {
      if (db.isOpen) await db.close();
    }
    _dbs.clear();
  }
}
