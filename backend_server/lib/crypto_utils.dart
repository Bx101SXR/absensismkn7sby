import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto_pkg;
import 'package:path/path.dart' as p;
import 'package:pointycastle/export.dart';

/// Utilitas kriptografi SIHADIR:
/// - AES-256-GCM (kerahasiaan data sensitif: no. HP, koordinat GPS)
/// - SHA-256 (integritas baris database multi-node)
/// - PBKDF2-HMAC-SHA256 (hash kata sandi pengguna)
/// - JWT HS256 (token sesi otorisasi)
class CryptoUtils {
  final Uint8List aesKey;
  final Uint8List jwtKey;
  static final Random _rng = Random.secure();

  CryptoUtils({required this.aesKey, required this.jwtKey});

  /// Muat atau buat kunci 256-bit dari env (`AES_KEY`/`JWT_KEY`) atau folder `keys/`.
  static Future<CryptoUtils> init(String baseDir, {Map<String, String>? env}) async {
    final sourceEnv = env ?? Platform.environment;
    final aesFromEnv = _parseKeyEnv(sourceEnv['AES_KEY'], 32);
    final jwtFromEnv = _parseKeyEnv(sourceEnv['JWT_KEY'], 32);

    final keysDir = Directory(p.join(baseDir, 'keys'));
    if (aesFromEnv == null || jwtFromEnv == null) {
      if (!await keysDir.exists()) {
        await keysDir.create(recursive: true);
      }
    }
    final aes = aesFromEnv ?? await _loadOrCreateKey(p.join(keysDir.path, 'aes_key.key'), 32);
    final jwt = jwtFromEnv ?? await _loadOrCreateKey(p.join(keysDir.path, 'jwt_key.key'), 32);
    return CryptoUtils(aesKey: aes, jwtKey: jwt);
  }

  static Uint8List? _parseKeyEnv(String? raw, int length) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim();
    if (s.length == length * 2 && RegExp(r'^[0-9a-fA-F]+$').hasMatch(s)) {
      final out = Uint8List(length);
      for (var i = 0; i < length; i++) {
        out[i] = int.parse(s.substring(i * 2, i * 2 + 2), radix: 16);
      }
      return out;
    }
    // Jika diisi passphrase biasa, turunkan ke 32 byte via SHA-256
    return Uint8List.fromList(crypto_pkg.sha256.convert(utf8.encode(s)).bytes);
  }

  static CryptoUtils ephemeral() {
    return CryptoUtils(
      aesKey: randomBytes(32),
      jwtKey: randomBytes(32),
    );
  }

  static Future<Uint8List> _loadOrCreateKey(String path, int length) async {
    final file = File(path);
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      if (bytes.length == length) return bytes;
    }
    final bytes = randomBytes(length);
    await file.writeAsBytes(bytes, flush: true);
    return bytes;
  }

  static Uint8List randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _rng.nextInt(256);
    }
    return out;
  }

  // ---------------- AES-256-GCM ----------------

  String? encryptText(String? text) {
    if (text == null || text.isEmpty) return text;
    if (text.startsWith('enc:')) return text;

    final nonce = randomBytes(12);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(KeyParameter(aesKey), 128, nonce, Uint8List(0)),
      );
    final plain = Uint8List.fromList(utf8.encode(text));
    final encrypted = cipher.process(plain);

    final combined = Uint8List(nonce.length + encrypted.length)
      ..setAll(0, nonce)
      ..setAll(nonce.length, encrypted);
    return 'enc:${base64Encode(combined)}';
  }

  String? decryptText(String? token) {
    if (token == null || token.isEmpty) return token;
    if (!token.startsWith('enc:')) return token;

    final raw = base64Decode(token.substring(4));
    if (raw.length < 13) return null;
    final nonce = raw.sublist(0, 12);
    final ct = raw.sublist(12);

    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        false,
        AEADParameters(KeyParameter(aesKey), 128, nonce, Uint8List(0)),
      );
    final decrypted = cipher.process(ct);
    return utf8.decode(decrypted);
  }

  // ---------------- SHA-256 ----------------

  static String sha256Map(Map<String, dynamic> data) {
    final sortedKeys = data.keys.toList()..sort();
    final ordered = <String, dynamic>{};
    for (final k in sortedKeys) {
      ordered[k] = data[k];
    }
    final encoded = utf8.encode(jsonEncode(ordered));
    return crypto_pkg.sha256.convert(encoded).toString();
  }

  static String sha256String(String input) {
    return crypto_pkg.sha256.convert(utf8.encode(input)).toString();
  }

  // ---------------- PBKDF2 Password Hash ----------------

  static String hashPassword(String password, {int iterations = 10000}) {
    final salt = randomBytes(16);
    final derived = _pbkdf2(password, salt, iterations, 32);
    return 'pbkdf2:sha256:$iterations\$${base64UrlEncode(salt)}\$${base64UrlEncode(derived)}';
  }

  static bool verifyPassword(String password, String? storedHash) {
    if (storedHash == null || !storedHash.startsWith('pbkdf2:sha256:')) {
      return false;
    }
    try {
      final parts = storedHash.split('\$');
      if (parts.length != 3) return false;
      final iterStr = parts[0].split(':').last;
      final iterations = int.parse(iterStr);
      final salt = base64Url.decode(parts[1]);
      final expected = base64Url.decode(parts[2]);
      final actual = _pbkdf2(password, salt, iterations, expected.length);
      return _constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  static Uint8List _pbkdf2(
    String password,
    Uint8List salt,
    int iterations,
    int keyLength,
  ) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(salt, iterations, keyLength));
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  // ---------------- JWT HS256 ----------------

  String jwtEncode(Map<String, dynamic> payload, {int ttlSeconds = 8 * 3600}) {
    final body = Map<String, dynamic>.from(payload)
      ..['exp'] = (DateTime.now().millisecondsSinceEpoch ~/ 1000) + ttlSeconds;
    final head = _b64Url(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})));
    final pay = _b64Url(utf8.encode(jsonEncode(body)));
    final sig = _b64Url(_hmacSha256('$head.$pay'));
    return '$head.$pay.$sig';
  }

  Map<String, dynamic>? jwtDecode(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final expectedSig = _b64Url(_hmacSha256('${parts[0]}.${parts[1]}'));
      if (!_constantTimeEquals(utf8.encode(parts[2]), utf8.encode(expectedSig))) {
        return null;
      }
      final body = jsonDecode(utf8.decode(_unb64Url(parts[1]))) as Map<String, dynamic>;
      final exp = (body['exp'] as num?)?.toInt() ?? 0;
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      return exp > nowSec ? body : null;
    } catch (_) {
      return null;
    }
  }

  List<int> _hmacSha256(String data) {
    final hmac = crypto_pkg.Hmac(crypto_pkg.sha256, jwtKey);
    return hmac.convert(utf8.encode(data)).bytes;
  }

  static String _b64Url(List<int> bytes) {
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static Uint8List _unb64Url(String str) {
    final pad = (4 - str.length % 4) % 4;
    return base64Url.decode(str + '=' * pad);
  }
}
