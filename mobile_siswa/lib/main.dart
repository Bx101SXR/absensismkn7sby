import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import 'services/student_api.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SiswaApp());
}

class SiswaApp extends StatelessWidget {
  const SiswaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SIHADIR Siswa',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D3B8E)),
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      ),
      home: const SiswaHomePage(),
    );
  }
}

enum _Sec { loading, offline, register, home, scan, result, izin, history }

class SiswaHomePage extends StatefulWidget {
  const SiswaHomePage({super.key});

  @override
  State<SiswaHomePage> createState() => _SiswaHomePageState();
}

class _SiswaHomePageState extends State<SiswaHomePage> {
  final _api = StudentApi();
  _Sec _sec = _Sec.loading;
  String _deviceId = '';
  String _schoolName = 'SMKN 7 Surabaya';
  String _cutoff = '07:00';
  String _radiusM = '150';
  Map<String, dynamic>? _student;
  Map<String, dynamic>? _summary;
  String? _err;

  final _nisCtrl = TextEditingController(); // NISN siswa (ID login)
  final _pwCtrl = TextEditingController();

  MobileScannerController? _scannerCtrl;
  bool _torchOn = false;
  final _qrCtrl = TextEditingController();
  bool _busy = false;
  Map<String, dynamic>? _lastResult;

  String _izinType = 'Izin';
  final _izinDateCtrl = TextEditingController();
  final _izinReasonCtrl = TextEditingController();
  Uint8List? _suratBytes; // gambar surat sakit (opsional, hanya untuk Sakit)
  List<Map<String, dynamic>> _myIzin = [];
  List<Map<String, dynamic>> _myHistory = [];

  bool get _canUseLiveCamera =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _scannerCtrl?.dispose();
    _qrCtrl.dispose();
    _izinDateCtrl.dispose();
    _izinReasonCtrl.dispose();
    _nisCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    setState(() {
      _sec = _Sec.loading;
      _err = null;
    });
    _deviceId = await _api.getOrCreateDeviceId();
    try {
      final cfg = await _api.getConfig();
      _schoolName = cfg['school']?.toString() ?? _schoolName;
      _cutoff = cfg['cutoff']?.toString() ?? _cutoff;
      _radiusM = cfg['radius_m']?.toString() ?? _radiusM;

      final st = await _api.deviceStatus(_deviceId);
      if (st['registered'] == true) {
        final summ = await _api.getSummary(_deviceId);
        setState(() {
          _student = Map<String, dynamic>.from(st['student'] as Map);
          _summary = summ['ok'] == true ? summ : null;
          _sec = _Sec.home;
        });
      } else {
        setState(() {
          _student = null;
          _sec = _Sec.register;
        });
      }
    } catch (e) {
      setState(() {
        _err = 'Tidak dapat terhubung ke server: $e';
        _sec = _Sec.offline;
      });
    }
  }

  Future<void> _openScanner() async {
    if (_canUseLiveCamera) {
      final old = _scannerCtrl;
      _scannerCtrl = null;
      await old?.dispose();
      if (!mounted) return;
      _scannerCtrl = MobileScannerController();
      _torchOn = false;
    }
    setState(() {
      _busy = false;
      _sec = _Sec.scan;
    });
  }

  Future<void> _closeScanner() async {
    final old = _scannerCtrl;
    _scannerCtrl = null;
    setState(() => _sec = _Sec.home);
    await old?.dispose();
  }

  Future<void> _login() async {
    final nisn = _nisCtrl.text.trim();
    final pw = _pwCtrl.text;
    if (nisn.isEmpty || pw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan NISN/No. HP dan password'), backgroundColor: Colors.red),
      );
      return;
    }
    final res = await _api.studentLogin(_deviceId, nisn, pw);
    if (!mounted) return;
    if (res['ok'] == true) {
      _pwCtrl.clear();
      final mustChange = (res['student'] as Map?)?['must_change'] == true;
      if (mustChange) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Anda masih memakai password default (NISN). Sebaiknya segera ganti password.'),
            backgroundColor: Color(0xFFF59E0B),
          ),
        );
      }
      await _init();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res['message']?.toString() ?? 'Gagal masuk'), backgroundColor: Colors.red),
      );
    }
  }

  /// Pilih gambar surat sakit dari kamera atau galeri (maks 2 MB).
  Future<void> _pickSurat() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ambil Foto'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari Galeri'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final picker = ImagePicker();
      final xf = await picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (xf == null) return;
      final bytes = await xf.readAsBytes();
      if (bytes.length > 2 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ukuran gambar melebihi 2 MB. Coba foto ulang atau pilih gambar lain.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      setState(() {
        _suratBytes = bytes;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat gambar: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _changePassword() async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ganti Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: oldCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password lama', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: newCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password baru (min. 6)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan')),
        ],
      ),
    );
    if (ok != true) {
      oldCtrl.dispose();
      newCtrl.dispose();
      return;
    }
    final res = await _api.changePassword(_deviceId, oldCtrl.text, newCtrl.text);
    oldCtrl.dispose();
    newCtrl.dispose();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? (res['ok'] == true ? 'Berhasil' : 'Gagal')),
        backgroundColor: res['ok'] == true ? const Color(0xFF16A34A) : Colors.red,
      ),
    );
  }

  /// Ambil lokasi GPS ASLI dari perangkat. Tidak bisa diketik/di-override manual
  /// oleh siswa; deteksi mock dikirim ke server (ditolak bila lokasi palsu).
  Future<Position> _getCurrentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw 'GPS perangkat mati. Aktifkan Lokasi/GPS lalu coba lagi.';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      throw 'Izin lokasi ditolak. Aktifkan izin lokasi untuk aplikasi ini.';
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  Future<void> _submitQr(String qr) async {
    if (_busy || qr.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final pos = await _getCurrentPosition();
      final res = await _api.submitAbsen(
        deviceId: _deviceId,
        qr: qr.trim(),
        lat: pos.latitude,
        lng: pos.longitude,
        accuracy: pos.accuracy,
        mock: pos.isMocked,
      );
      final old = _scannerCtrl;
      _scannerCtrl = null;
      await old?.dispose();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lastResult = res;
        _sec = _Sec.result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _logoutStudent() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Akun Siswa'),
        content: const Text('Anda akan keluar dari sesi siswa saat ini dan kembali ke halaman login.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final old = _scannerCtrl;
      _scannerCtrl = null;
      await old?.dispose();
      await _api.resetDeviceSession();
      await _init();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D3B8E),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SIHADIR · $_schoolName', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text(
              _student != null
                  ? '${_student!['name']} · ${_student!['kelas']}'
                  : 'Aplikasi Absensi Siswa',
              style: const TextStyle(fontSize: 12, color: Color(0xFFCFDCFF)),
            ),
          ],
        ),
        actions: [
          IconButton(tooltip: 'Muat ulang', icon: const Icon(Icons.refresh), onPressed: _init),
          if (_student != null)
            IconButton(
              tooltip: 'Ganti Password',
              icon: const Icon(Icons.key),
              onPressed: _changePassword,
            ),
          if (_student != null)
            IconButton(
              tooltip: 'Keluar',
              icon: const Icon(Icons.logout),
              onPressed: _logoutStudent,
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: _buildBody(),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_sec) {
      case _Sec.loading:
        return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));

      case _Sec.offline:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.cloud_off, size: 54, color: Colors.red),
                const SizedBox(height: 12),
                Text(_err ?? 'Server tidak terjangkau', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _init, child: const Text('Coba Lagi')),
              ],
            ),
          ),
        );

      case _Sec.register:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.verified_user_outlined, size: 44, color: Color(0xFF0D3B8E)),
                const SizedBox(height: 10),
                const Text('Login Siswa', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text(
                  'Masuk dengan NISN atau No. HP/WA, lalu password. Password awal = NISN kamu — segera ganti setelah masuk.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _nisCtrl,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(
                    labelText: 'NISN / No. HP',
                    helperText: 'Nomor Induk Siswa Nasional atau No. HP/WA kamu',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pwCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _login(),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _login,
                    child: const Text('Masuk'),
                  ),
                ),
              ],
            ),
          ),
        );

      case _Sec.home:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Info Bar Jam Masuk & Radius
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        const Text('Jam Masuk', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        Text('$_cutoff WIB', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      ],
                    ),
                    Container(width: 1, height: 30, color: const Color(0xFFE2E8F0)),
                    Column(
                      children: [
                        const Text('Radius Sekolah', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                        Text('$_radiusM meter', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_summary != null) ...[
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _summary!['today'] == null
                            ? 'Hari Ini: Belum Absen'
                            : 'Hari Ini: ${_summary!['today']['status']} (${_summary!['today']['time']}'
                                '${(_summary!['today']['checkout_time']?.toString() ?? '').isNotEmpty ? ' · Pulang ${_summary!['today']['checkout_time']}' : ''})',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Bulan Ini: Hadir ${_summary!['month']['hadir']} · Terlambat ${_summary!['month']['terlambat']} · '
                        'Izin/Sakit ${_summary!['month']['izin_sakit']} · Alpa ${_summary!['month']['alpa']}',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            // Main Scan CTA Card
            InkWell(
              onTap: _openScanner,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0D3B8E), Color(0xFF1E40AF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.qr_code_scanner_rounded, size: 64, color: Colors.white),
                    SizedBox(height: 12),
                    Text('Scan QR & Absen', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text('Ketuk untuk membuka kamera pemindai QR', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                    icon: const Icon(Icons.note_add_outlined),
                    label: const Text('Izin / Sakit'),
                    onPressed: () async {
                      final n = DateTime.now();
                      _izinDateCtrl.text =
                          '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
                      final list = await _api.getMyIzin(_deviceId);
                      if (!mounted) return;
                      setState(() {
                        _myIzin = list;
                        _sec = _Sec.izin;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                    icon: const Icon(Icons.history),
                    label: const Text('Riwayat'),
                    onPressed: () async {
                      final list = await _api.getHistory(_deviceId);
                      if (!mounted) return;
                      setState(() {
                        _myHistory = list;
                        _sec = _Sec.history;
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626),
                side: const BorderSide(color: Color(0xFFFEE2E2)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Keluar'),
              onPressed: _logoutStudent,
            ),
          ],
        );

      case _Sec.scan:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Kamera Scan QR Code', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    if (_canUseLiveCamera)
                      IconButton(
                        tooltip: 'Lampu Flash',
                        icon: Icon(_torchOn ? Icons.flash_on : Icons.flash_off),
                        onPressed: () {
                          _scannerCtrl?.toggleTorch();
                          setState(() => _torchOn = !_torchOn);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                // Camera Viewfinder (Selalu tampil: Live Camera di HP Android/iOS, Preview Frame di Desktop)
                SizedBox(
                  height: 270,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_canUseLiveCamera && _scannerCtrl != null)
                          MobileScanner(
                            controller: _scannerCtrl,
                            placeholderBuilder: (_, __) => Container(
                              color: const Color(0xFF0F172A),
                              child: const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  CircularProgressIndicator(color: Color(0xFF38BDF8)),
                                  SizedBox(height: 12),
                                  Text(
                                    'Membuka kamera QR...',
                                    style: TextStyle(color: Colors.white70, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                            errorBuilder: (_, error, __) {
                              final msg = error.errorCode == MobileScannerErrorCode.permissionDenied
                                  ? 'Izin kamera ditolak. Aktifkan izin Kamera di Pengaturan HP lalu coba lagi.'
                                  : 'Kamera tidak dapat dibuka (${error.errorCode.name}): ${error.errorDetails?.message ?? 'Periksa izin kamera perangkat'}';
                              return Container(
                                color: const Color(0xFF0F172A),
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.videocam_off_outlined, size: 40, color: Color(0xFFF87171)),
                                    const SizedBox(height: 8),
                                    Text(
                                      msg,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: Colors.white, fontSize: 12),
                                    ),
                                    const SizedBox(height: 10),
                                    FilledButton.icon(
                                      icon: const Icon(Icons.refresh, size: 16),
                                      label: const Text('Coba Buka Kamera'),
                                      onPressed: _openScanner,
                                    ),
                                  ],
                                ),
                              );
                            },
                            onDetect: (cap) {
                              final code = cap.barcodes.firstOrNull?.rawValue;
                              if (code != null && !_busy) _submitQr(code);
                            },
                          )
                        else
                          Container(
                            color: const Color(0xFF0F172A),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.videocam_outlined, size: 48, color: Colors.white54),
                                SizedBox(height: 8),
                                Text(
                                  'Preview Kamera QR (Android / iOS)',
                                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                                ),
                                SizedBox(height: 4),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 24),
                                  child: Text(
                                    'Kamera aktif otomatis di HP Android/iOS. Di Windows, ketik token QR di bawah.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white60, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        // Viewfinder Overlay Frame
                        IgnorePointer(
                          child: Center(
                            child: Container(
                              width: 185,
                              height: 185,
                              decoration: BoxDecoration(
                                border: Border.all(color: const Color(0xFF38BDF8), width: 2.5),
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _qrCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Atau ketik kode QR manual',
                    prefixIcon: Icon(Icons.qr_code),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF3FB),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.my_location, size: 18, color: Color(0xFF0D3B8E)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Lokasi GPS diambil otomatis dari perangkat saat kirim absensi. Pastikan GPS aktif & tidak memakai fake GPS.',
                          style: TextStyle(fontSize: 12, color: Color(0xFF475569)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : () => _submitQr(_qrCtrl.text),
                  child: Text(_busy ? 'Memvalidasi QR & GPS...' : 'Kirim Absensi'),
                ),
                TextButton(onPressed: _closeScanner, child: const Text('Batal')),
              ],
            ),
          ),
        );

      case _Sec.result:
        final ok = _lastResult?['ok'] == true;
        final status = _lastResult?['status']?.toString() ?? 'Ditolak';
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  ok ? Icons.check_circle : Icons.block,
                  size: 60,
                  color: ok ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                ),
                const SizedBox(height: 12),
                Text(
                  ok ? status : 'Ditolak',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(_lastResult?['message']?.toString() ?? '', textAlign: TextAlign.center),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () async {
                    final summ = await _api.getSummary(_deviceId);
                    if (!mounted) return;
                    setState(() {
                      _summary = summ['ok'] == true ? summ : _summary;
                      _sec = _Sec.home;
                    });
                  },
                  child: const Text('Selesai'),
                ),
              ],
            ),
          ),
        );

      case _Sec.izin:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Ajukan Izin / Sakit', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _izinType,
                  decoration: const InputDecoration(labelText: 'Jenis', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'Izin', child: Text('Izin')),
                    DropdownMenuItem(value: 'Sakit', child: Text('Sakit')),
                  ],
                  onChanged: (v) => setState(() {
                    _izinType = v ?? 'Izin';
                    if (_izinType != 'Sakit') {
                      _suratBytes = null;
                    }
                  }),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _izinDateCtrl,
                  decoration: const InputDecoration(labelText: 'Tanggal', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _izinReasonCtrl,
                  decoration: const InputDecoration(labelText: 'Alasan', border: OutlineInputBorder()),
                ),
                if (_izinType == 'Sakit') ...[
                  const SizedBox(height: 14),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Surat Keterangan Sakit (opsional)',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Foto surat dokter/keterangan sakit (JPG/PNG, maks 2 MB).',
                        style: TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                  ),
                  const SizedBox(height: 8),
                  if (_suratBytes != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(_suratBytes!, height: 160, fit: BoxFit.cover),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickSurat,
                          icon: const Icon(Icons.photo_camera_back_outlined, size: 18),
                          label: Text(_suratBytes == null ? 'Pilih / Foto Surat' : 'Ganti Gambar'),
                        ),
                      ),
                      if (_suratBytes != null) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Hapus gambar',
                          onPressed: () => setState(() {
                            _suratBytes = null;
                          }),
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () async {
                    final res = await _api.submitIzin(
                      deviceId: _deviceId,
                      type: _izinType,
                      date: _izinDateCtrl.text,
                      reason: _izinReasonCtrl.text,
                      imageB64: (_izinType == 'Sakit' && _suratBytes != null)
                          ? base64Encode(_suratBytes!)
                          : null,
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(res['message']?.toString() ?? '')),
                    );
                    if (res['ok'] == true) {
                      setState(() {
                        _suratBytes = null;
                        _izinReasonCtrl.clear();
                      });
                    }
                    final list = await _api.getMyIzin(_deviceId);
                    setState(() => _myIzin = list);
                  },
                  child: const Text('Kirim'),
                ),
                const Divider(height: 24),
                ..._myIzin.map((l) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${l['date']} · ${l['type']}'),
                      trailing: Text(l['status'].toString()),
                    )),
                OutlinedButton(onPressed: () => setState(() => _sec = _Sec.home), child: const Text('Kembali')),
              ],
            ),
          ),
        );

      case _Sec.history:
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Riwayat Absensi', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ..._myHistory.map((h) {
                  final co = h['checkout_time']?.toString() ?? '';
                  final sub = co.isNotEmpty ? 'Masuk: ${h['time']} · Pulang: $co' : 'Masuk: ${h['time']}';
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${h['date']}'),
                    subtitle: Text(sub),
                    trailing: Text(h['status'].toString()),
                  );
                }),
                const SizedBox(height: 10),
                OutlinedButton(onPressed: () => setState(() => _sec = _Sec.home), child: const Text('Kembali')),
              ],
            ),
          ),
        );
    }
  }
}
