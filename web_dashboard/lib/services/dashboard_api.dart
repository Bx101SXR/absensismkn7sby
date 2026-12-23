import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class DashboardApi {
  static const String _envApiUrl = String.fromEnvironment('API_URL');
  static String get defaultUrl =>
      _envApiUrl.isNotEmpty ? _envApiUrl.replaceAll(RegExp(r'/+$'), '') : 'http://localhost:5000';
  final http.Client client;
  String? token;

  DashboardApi({http.Client? client}) : client = client ?? http.Client();

  Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('sihadir_dash_url') ?? defaultUrl;
  }

  Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sihadir_dash_url', url.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  Future<void> saveToken(String? tok) async {
    token = tok;
    final prefs = await SharedPreferences.getInstance();
    if (tok == null) {
      await prefs.remove('sihadir_dash_jwt');
    } else {
      await prefs.setString('sihadir_dash_jwt', tok);
    }
  }

  Future<String?> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    token = prefs.getString('sihadir_dash_jwt');
    return token;
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<Map<String, dynamic>> getJson(String path) async {
    final base = await getBaseUrl();
    final resp = await client.get(Uri.parse('$base$path'), headers: _headers).timeout(const Duration(seconds: 10));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Uint8List> getBytes(String path) async {
    final base = await getBaseUrl();
    final resp = await client.get(Uri.parse('$base$path'), headers: _headers).timeout(const Duration(seconds: 15));
    return resp.bodyBytes;
  }

  Future<Map<String, dynamic>> postJson(String path, Map<String, dynamic> body) async {
    final base = await getBaseUrl();
    final resp = await client
        .post(Uri.parse('$base$path'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 10));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> putJson(String path, Map<String, dynamic> body) async {
    final base = await getBaseUrl();
    final resp = await client
        .put(Uri.parse('$base$path'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 10));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> deleteJson(String path) async {
    final base = await getBaseUrl();
    final resp = await client.delete(Uri.parse('$base$path'), headers: _headers).timeout(const Duration(seconds: 10));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }
}
