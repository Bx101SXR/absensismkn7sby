import 'package:flutter/material.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/models/user.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _api = ApiService();
  User? _user;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    try {
      final result = await _api.me();
      if (mounted && result['ok'] == true) {
        setState(() {
          _user = User.fromJson(result['user'] as Map<String, dynamic>);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    try {
      await _api.logout();
    } catch (_) {
      // Server tidak terjangkau; tetap hapus auth lokal.
    }
    await _api.clearAuth();
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Beranda'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: 'Keluar',
          ),
        ],
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.school, size: 80, color: Color(0xFF1F5C8D)),
            const SizedBox(height: 24),
            Text(
              'Selamat datang, ${_user?.name ?? '-'}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            Text(
              '${_user?.role.toUpperCase() ?? '-'}',
              style: const TextStyle(fontSize: 14, color: Color(0xFF757575)),
            ),
            const SizedBox(height: 32),
            if (_user?.role == 'admin') ...[
              _menuButton(Icons.settings, 'Pengaturan Sekolah', '/pengaturan'),
              _menuButton(Icons.people, 'Kelola Siswa', '/master'),
            ],
            if (_user?.role == 'guru' || _user?.role == 'bk') ...[
              _menuButton(Icons.assignment, 'Rekap Absensi', '/rekap'),
              _menuButton(Icons.event_note, 'Pengajuan Izin', '/izin-list'),
            ],
            if (_user?.role == 'wali') ...[
              _menuButton(Icons.child_care, 'Riwayat Anak', '/wali'),
            ],
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () => Navigator.pushNamed(context, '/absen'),
              icon: const Icon(Icons.check_circle),
              label: const Text('Absen Siswa'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menuButton(IconData icon, String label, String route) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () => Navigator.pushNamed(context, route),
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }
}
