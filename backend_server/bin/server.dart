import 'dart:async';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sihadir_backend/server_handler.dart';
import 'package:sihadir_backend/sihadir_service.dart';

Future<void> main() async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '5000') ?? 5000;
  final dataDir = Platform.environment['SIHADIR_DATA'] ?? p.join(Directory.current.path, 'sihadir_data');
  // C1: Mode demo HANYA aktif bila SIHADIR_DEMO di-set truthy (1/true/yes/on).
  // Default (produksi) = false, sehingga kode reset TIDAK pernah dikembalikan di
  // response HTTP dan akun demo tidak ikut di-seed. Jangan set di produksi.
  final demoFlag = (Platform.environment['SIHADIR_DEMO'] ?? '').trim().toLowerCase();
  final demoMode = demoFlag == 'true' || demoFlag == '1' || demoFlag == 'yes' || demoFlag == 'on';
  final service = await SihadirService.openAt(dataDir, demoMode: demoMode);
  if (demoMode) {
    print('[SIHADIR] PERINGATAN: MODE DEMO aktif — jangan gunakan di produksi.');
  }
  final handler = SihadirHttpHandler(service);

  // Auto-hapus log & audit (rejections + notifs) yang lebih tua dari 1 hari.
  // Dijalankan sekali saat start, lalu tiap 6 jam, agar halaman Log & Audit
  // hanya menyimpan maksimal ~1 hari terakhir.
  Future<void> purgeLogs() async {
    try {
      final n = await service.purgeOldLogs(const Duration(days: 1));
      if (n > 0) print('[SIHADIR] Auto-hapus log: $n baris lama dibersihkan.');
    } catch (e) {
      stderr.writeln('[SIHADIR] Gagal auto-hapus log: $e');
    }
  }

  await purgeLogs();
  Timer.periodic(const Duration(hours: 6), (_) => purgeLogs());

  final certPath = Platform.environment['SSL_CERT'];
  final keyPath = Platform.environment['SSL_KEY'];

  HttpServer server;
  if (certPath != null && keyPath != null && File(certPath).existsSync() && File(keyPath).existsSync()) {
    final ctx = SecurityContext()
      ..useCertificateChain(certPath)
      ..usePrivateKey(keyPath);
    server = await HttpServer.bindSecure(InternetAddress.anyIPv4, port, ctx);
    print('SIHADIR Backend HTTPS berjalan di https://0.0.0.0:$port');
  } else {
    server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    print('SIHADIR Backend HTTP berjalan di http://0.0.0.0:$port');
  }

  await for (final req in server) {
    handler.handle(req);
  }
}
