import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sihadir_backend/crypto_utils.dart';
import 'package:sihadir_backend/multi_node_store.dart';
import 'package:sihadir_backend/sihadir_service.dart';
import 'package:sihadir_backend/server_handler.dart';

Future<void> main() async {
  final baseDir = Directory.current.path;
  final crypto = await CryptoUtils.init(baseDir);
  final store = await MultiNodeStore.open(
    dataDir: p.join(baseDir, 'data'),
    crypto: crypto,
  );
  final service = SihadirService(store: store, crypto: crypto, demoMode: true);
  await service.seed();

  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 5000;
  final handler = SihadirHttpHandler(service);
  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  print('SIHADIR Dart berjalan di http://localhost:$port');
  await for (final request in server) {
    final path = request.uri.path;
    final isApi =
        path.startsWith('/api/') || path == '/qr.svg' || path.startsWith('/export/');
    try {
      if (isApi) {
        await handler.handle(request);
      } else {
        await serveStatic(request, baseDir, path);
      }
    } catch (error, stack) {
      print('SERVER ERROR: $error\n$stack');
      try {
        final res = request.response;
        res.statusCode = 500;
        res.headers.contentType = ContentType.json;
        res.write(jsonEncode({'ok': false, 'message': 'Kesalahan server'}));
        await res.close();
      } catch (_) {}
    }
  }
}

Future<void> serveStatic(HttpRequest request, String baseDir, String path) async {
  final webDir = p.join(baseDir, 'flutter_app', 'build', 'web');
  var relative = path == '/' ? 'index.html' : path.substring(1);
  if (relative.contains('..')) relative = 'index.html';
  var file = File(p.join(webDir, relative));
  if (!await file.exists()) file = File(p.join(webDir, 'index.html'));
  if (!await file.exists()) {
    final res = request.response;
    res.statusCode = 404;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode({'ok': false, 'message': 'Flutter build/web belum ditemukan'}));
    await res.close();
    return;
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
  final res = request.response;
  res.headers.contentType = ContentType.parse(types[ext] ?? 'application/octet-stream');
  res.headers.set('Access-Control-Allow-Origin', '*');
  res.add(await file.readAsBytes());
  await res.close();
}
