import 'dart:io';

import 'package:flutter/material.dart';
import 'package:sihadir_mobile/screens/login_screen.dart';
import 'package:sihadir_mobile/screens/absen_screen.dart';
import 'package:sihadir_mobile/screens/device_register_screen.dart';
import 'package:sihadir_mobile/screens/home_screen.dart';
import 'package:sihadir_mobile/screens/pengaturan_screen.dart';
import 'package:sihadir_mobile/screens/master_screen.dart';
import 'package:sihadir_mobile/screens/rekap_screen.dart';
import 'package:sihadir_mobile/screens/wali_screen.dart';
import 'package:sihadir_mobile/screens/izin_ajukan_screen.dart';
import 'package:sihadir_mobile/screens/izin_list_screen.dart';
import 'package:sihadir_mobile/screens/riwayat_screen.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/services/security_service.dart';

Future<void> main() async {
  // Anti-reverse-engineering gate (hanya Android): build debug atau perangkat
  // yang dikoreksi/tidak utuh tidak boleh menjalankan UI aplikasi.
  // iOS/web dilewati agar debug build di platform non-Android tetap berjalan.
  if (Platform.isAndroid) {
    try {
      await SecurityService.assertReleaseMode();
      final verdict = await SecurityService.assertDeviceIntegrity();
      if (!verdict.ok) {
        for (final reason in verdict.reasons) {
          print('SIHADIR security: $reason');
        }
        exit(1); // kode keluar non-nol = pemeriksaan keamanan gagal
      }
    } catch (error) {
      print('SIHADIR security gate gagal: $error');
      exit(1); // kode keluar non-nol = pemeriksaan keamanan gagal
    }
  }

  runApp(const SihadirApp());
}

class SihadirApp extends StatefulWidget {
  const SihadirApp({super.key});

  @override
  State<SihadirApp> createState() => _SihadirAppState();
}

class _SihadirAppState extends State<SihadirApp> {
  final ApiService _api = ApiService();
  bool _loading = true;
  bool _authenticated = false;

  @override
  void initState() {
    super.initState();
    _initAuth();
  }

  Future<void> _initAuth() async {
    await _api.initBaseUrl();
    final loaded = await _api.loadStoredAuth();
    if (mounted) {
      setState(() {
        _authenticated = loaded;
        _loading = false;
      });
    }
  }

  Future<void> _logout() async {
    try {
      await _api.logout();
    } catch (_) {
      // Server tidak terjangkau; tetap hapus auth lokal agar aplikasi bisa dijalankan.
    }
    if (mounted) {
      setState(() {
        _authenticated = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return MaterialApp(
        title: 'SIHADIR',
        theme: ThemeData.light(),
        home: const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return MaterialApp(
      title: 'SIHADIR',
      theme: ThemeData.light(),
      home: _authenticated ? const HomeScreen() : const LoginScreen(),
      routes: {
        '/login': (context) => const LoginScreen(),
        '/absen': (context) => const AbsenScreen(),
        '/device-register': (context) => const DeviceRegisterScreen(),
        '/home': (context) => const HomeScreen(),
        '/pengaturan': (context) => const PengaturanScreen(),
        '/master': (context) => const MasterScreen(),
        '/rekap': (context) => const RekapScreen(),
        '/wali': (context) => const WaliScreen(),
        '/izin-list': (context) => const IzinListScreen(),
      },
      onGenerateRoute: (settings) {
        if (_authenticated && settings.name == '/login') {
          return MaterialPageRoute(builder: (_) => const HomeScreen());
        }
        // Rute dengan parameter
        if (settings.name == '/izin-ajukan') {
          final args = settings.arguments as Map<String, dynamic>?;
          final deviceId = args?['deviceId'] as String?;
          if (deviceId != null) {
            return MaterialPageRoute(
              builder: (_) => IzinAjukanScreen(deviceId: deviceId),
            );
          }
        }
        if (settings.name == '/riwayat') {
          final args = settings.arguments as Map<String, dynamic>?;
          final deviceId = args?['deviceId'] as String?;
          if (deviceId != null) {
            return MaterialPageRoute(
              builder: (_) => RiwayatScreen(deviceId: deviceId),
            );
          }
        }
        return null;
      },
    );
  }
}
