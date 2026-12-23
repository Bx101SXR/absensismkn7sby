import 'dart:convert';
import 'package:http/http.dart' as http;

/// Klien REST API sederhana untuk sinkronisasi dengan Supabase (PostgreSQL).
class SupabaseRestClient {
  final String baseUrl;
  final String apiKey;
  final http.Client? httpClient;

  SupabaseRestClient({
    required this.baseUrl,
    required this.apiKey,
    this.httpClient,
  });

  String get _cleanUrl => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Map<String, String> get _headers => {
        'apikey': apiKey.trim(),
        'Authorization': 'Bearer ${apiKey.trim()}',
        'Content-Type': 'application/json',
        'Prefer': 'return=representation',
      };

  Future<List<Map<String, dynamic>>> select(String table) async {
    final uri = Uri.parse('$_cleanUrl/rest/v1/$table');
    final client = httpClient ?? http.Client();
    try {
      final resp = await client.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('Supabase select error (${resp.statusCode}): ${resp.body}');
      }
      final body = resp.body.trim();
      if (body.isEmpty) return [];
      final decoded = jsonDecode(body);
      if (decoded is List) {
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return [];
    } finally {
      if (httpClient == null) client.close();
    }
  }

  Future<void> upsert(String table, Map<String, dynamic> row) async {
    final uri = Uri.parse('$_cleanUrl/rest/v1/$table?on_conflict=id');
    final client = httpClient ?? http.Client();
    try {
      final resp = await client
          .post(uri, headers: _headers, body: jsonEncode(row))
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw StateError('Supabase upsert error (${resp.statusCode}): ${resp.body}');
      }
    } finally {
      if (httpClient == null) client.close();
    }
  }
}
