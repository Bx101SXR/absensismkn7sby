import 'package:flutter/material.dart';
import 'package:sihadir_mobile/models/user.dart';
import 'package:sihadir_mobile/services/api_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final ApiService _api = ApiService();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _api.login(
        _usernameController.text.trim(),
        _passwordController.text.trim(),
      );
      await _api.saveToken(result['token'] as String);
      await _api.saveUser(User.fromJson(result['user'] as Map<String, dynamic>));
      if (mounted) Navigator.pushReplacementNamed(context, '/home');
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Terjadi kesalahan koneksi');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetPassword() async {
    final usernameController = TextEditingController();
    final codeController = TextEditingController();
    final passwordController = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Reset kata sandi'),
        content: TextField(
          controller: usernameController,
          decoration: const InputDecoration(labelText: 'Username'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, usernameController.text.trim()),
            child: const Text('Kirim kode'),
          ),
        ],
      ),
    );
    if (username == null || username.isEmpty) {
      usernameController.dispose();
      codeController.dispose();
      passwordController.dispose();
      return;
    }
    try {
      final requested = await _api.requestReset(username);
      if (!mounted) return;
      final demoCode = requested['demo_code']?.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(demoCode == null ? 'Kode dikirim bila akun terdaftar.' : 'Kode demo: $demoCode')),
      );
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Konfirmasi reset'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeController, decoration: const InputDecoration(labelText: 'Kode reset')),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kata sandi baru'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
            ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Simpan')),
          ],
        ),
      );
      if (confirmed != true) return;
      await _api.confirmReset(
        username: username,
        code: codeController.text.trim(),
        newPassword: passwordController.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kata sandi berhasil diubah')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    } finally {
      usernameController.dispose();
      codeController.dispose();
      passwordController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(Icons.check_circle_outline, size: 80, color: Color(0xFF1F5C8D)),
                const SizedBox(height: 24),
                const Text('SIHADIR', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Color(0xFF1F5C8D))),
                const Text('Sistem Monitoring Absensi Siswa', style: TextStyle(fontSize: 16, color: Color(0xFF757575))),
                const SizedBox(height: 48),
                TextField(
                  controller: _usernameController,
                  decoration: const InputDecoration(labelText: 'Username', prefixIcon: Icon(Icons.person)),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Kata Sandi', prefixIcon: Icon(Icons.lock)),
                ),
                const SizedBox(height: 24),
                if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _login,
                    child: _loading
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Masuk'),
                  ),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => Navigator.pushNamed(context, '/absen'),
                  child: const Text('Absen sebagai siswa (tanpa login)'),
                ),
                TextButton(onPressed: _resetPassword, child: const Text('Lupa kata sandi')),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pushNamed(context, '/device-register'),
                  child: const Text('Daftarkan perangkat baru'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
