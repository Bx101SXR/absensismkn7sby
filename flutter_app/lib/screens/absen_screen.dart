import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/services/security_service.dart';
import 'package:sihadir_mobile/models/user.dart';

class AbsenScreen extends StatefulWidget {
  const AbsenScreen({super.key});

  @override
  State<AbsenScreen> createState() => _AbsenScreenState();
}

class _AbsenScreenState extends State<AbsenScreen> {
  final ApiService _api = ApiService();
  final _qrController = TextEditingController();
  bool _loading = false;
  bool _checkingDevice = false;
  String? _deviceId;
  String? _studentName;
  String? _studentKelas;
  String? _error;
  String? _message;
  bool _messageIsError = false;
  SchoolConfig? _config;
  Position? _currentPosition;
  bool _locationLoading = false;
  RootCheckResult? _rootResult;
  MockLocationResult? _mockResult;
  bool _securityChecking = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _qrController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _loadConfig();
    await _getDeviceId();
    await _checkDeviceStatus();
  }

  Future<void> _loadConfig() async {
    try {
      final result = await _api.getConfig();
      if (result['ok'] == true && mounted) {
        setState(() {
          _config = SchoolConfig.fromJson(result);
        });
      }
    } catch (e) {
      // Config is optional for student absen
    }
  }

  Future<void> _getDeviceId() async {
    final info = DeviceInfoPlugin();
    String id;
    if (Platform.isAndroid) {
      final android = await info.androidInfo;
      id = android.id ?? '';
    } else if (Platform.isIOS) {
      final ios = await info.iosInfo;
      id = ios.identifierForVendor ?? '';
    } else {
      // Web / desktop: gunakan ID acak stabil disimpan di browser (placeholder).
      id = 'web-${DateTime.now().millisecondsSinceEpoch}';
    }
    if (mounted) setState(() => _deviceId = id);
  }

  Future<void> _checkDeviceStatus() async {
    if (_deviceId == null) return;
    setState(() => _checkingDevice = true);
    try {
      final result = await _api.checkDeviceStatus(_deviceId!);
      if (mounted) {
        setState(() {
          _checkingDevice = false;
          if (result['registered'] == true) {
            final s = result['student'];
            _studentName = s['name'] as String?;
            _studentKelas = s['kelas'] as String?;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _checkingDevice = false);
    }
  }

  Future<void> _getLocation() async {
    setState(() => _locationLoading = true);
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _error = 'Layanan lokasi tidak aktif. Aktifkan GPS.');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() => _error = 'Izin lokasi ditolak.');
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() => _error = 'Izin lokasi ditolak permanen. Buka pengaturan aplikasi.');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 30),
      );
      if (mounted) {
        setState(() {
          _currentPosition = position;
          _locationLoading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _locationLoading = false;
          _error = 'Gagal mendapatkan lokasi: $e';
        });
      }
    }
  }

  Future<void> _submitAbsen() async {
    if (_deviceId == null) {
      setState(() => _error = 'ID perangkat tidak tersedia.');
      return;
    }
    if (_studentName == null) {
      setState(() => _error = 'Perangkat belum terdaftar. Daftarkan perangkat terlebih dahulu.');
      return;
    }
    if (_qrController.text.trim().isEmpty) {
      setState(() => _error = 'Masukkan QR Code absensi.');
      return;
    }
    if (_currentPosition == null) {
      await _getLocation();
      if (_currentPosition == null) return;
    }

    // Pemeriksaan keamanan lokasi dan perangkat sebelum absensi dikirim.
    setState(() => _securityChecking = true);
    final integrity = await SecurityService.checkIntegrity(_currentPosition!);
    if (mounted) {
      setState(() {
        _rootResult = integrity.root;
        _mockResult = integrity.mock;
        _securityChecking = false;
      });
    }
    if (integrity.mock.isMock) {
      setState(() => _error =
          'Lokasi tidak dapat dipercaya: ${integrity.mock.reasons.join("; ")}. Gunakan GPS asli dan coba lagi.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });

    try {
      final result = await _api.submitAbsen(
        deviceId: _deviceId!,
        qr: _qrController.text.trim(),
        lat: _currentPosition!.latitude,
        lng: _currentPosition!.longitude,
        accuracy: _currentPosition!.accuracy,
        rootDetected: _rootResult?.isRooted ?? false,
        mockLocation: false,
        locationInjected: false,
      );

      final attendance = AttendanceResult.fromJson(result);
      if (mounted) {
        setState(() {
          _loading = false;
          if (attendance.ok) {
            _message = attendance.message ?? 'Absensi berhasil';
            _messageIsError = false;
            _qrController.clear();
            if (_rootResult?.isRooted == true) {
              _message =
                  '$_message\nPeringatan keamanan: perangkat terdeteksi di-root. Pemberitahuan telah dikirim ke orang tua, BK, dan guru.';
            }
          } else {
            _message = attendance.message ?? 'Absensi ditolak';
            _messageIsError = true;
          }
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = e.message;
          _messageIsError = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Terjadi kesalahan: $e';
          _messageIsError = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Absen Siswa'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Absensi GPS',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Absensi dengan verifikasi lokasi sekolah',
              style: TextStyle(color: Color(0xFF757575), fontSize: 14),
            ),
            const SizedBox(height: 24),

            if (_checkingDevice)
              const Center(child: CircularProgressIndicator())
            else if (_studentName != null) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.person, color: Color(0xFF1F5C8D)),
                  title: Text(_studentName!),
                  subtitle: Text('Kelas: $_studentKelas'),
                  trailing: const Icon(Icons.check_circle, color: Colors.green),
                ),
              ),
              const SizedBox(height: 16),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.warning, color: Colors.orange, size: 20),
                    SizedBox(width: 12),
                    Expanded(child: Text('Perangkat belum terdaftar. Daftarkan terlebih dahulu.')),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            TextField(
              controller: _qrController,
              decoration: const InputDecoration(
                labelText: 'QR Code Absensi',
                hintText: 'Masukkan kode QR yang diberikan sekolah',
                prefixIcon: Icon(Icons.qr_code_scanner),
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _locationLoading ? null : _getLocation,
                    icon: _locationLoading
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location),
                    label: Text(_currentPosition != null ? 'Lokasi tersedia' : 'Ambil Lokasi GPS'),
                  ),
                ),
                const SizedBox(width: 12),
                if (_currentPosition != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${_currentPosition!.latitude.toStringAsFixed(4)}, ${_currentPosition!.longitude.toStringAsFixed(4)}',
                      style: const TextStyle(fontSize: 12, color: Colors.green, fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
            if (_securityChecking)
              const SizedBox(
                height: 40,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_rootResult != null || _mockResult != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (_rootResult?.isRooted == true || _mockResult?.isMock == true)
                      ? Colors.orange.shade50
                      : Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: (_rootResult?.isRooted == true || _mockResult?.isMock == true)
                        ? Colors.orange.shade200
                        : Colors.green.shade200,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          (_rootResult?.isRooted == true || _mockResult?.isMock == true)
                              ? Icons.warning
                              : Icons.security,
                          color: (_rootResult?.isRooted == true || _mockResult?.isMock == true)
                              ? Colors.orange
                              : Colors.green,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Status keamanan: ${(_rootResult?.isRooted == true || _mockResult?.isMock == true) ? 'Perhatian' : 'Aman'}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (_rootResult != null && _rootResult!.isRooted) ...[
                      Text(
                        'Perangkat di-root: ${_rootResult!.reasons.join("; ")}',
                        style: const TextStyle(fontSize: 12, color: Colors.orange),
                      ),
                      const SizedBox(height: 4),
                    ],
                    if (_mockResult != null && _mockResult!.isMock) ...[
                      Text(
                        'Lokasi mencurigai: ${_mockResult!.reasons.join("; ")}',
                        style: const TextStyle(fontSize: 12, color: Colors.orange),
                      ),
                    ],
                  ],
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 14),
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _loading ? null : _submitAbsen,
                icon: _loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check_circle),
                label: Text(_loading ? 'Memproses...' : 'Absen Sekarang'),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _messageIsError ? Colors.red.shade50 : Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _messageIsError ? Colors.red.shade200 : Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    Icon(_messageIsError ? Icons.error : Icons.check_circle,
                        color: _messageIsError ? Colors.red : Colors.green),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_message!, style: TextStyle(color: _messageIsError ? Colors.red : Colors.green))),
                  ],
                ),
              ),
            ],
            if (_config != null) ...[
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Info Sekolah', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 8),
                      Text('Nama: ${_config!.schoolName}'),
                      Text('Radius: ${_config!.radiusM} meter'),
                      Text('Batas jam masuk: ${_config!.cutoff}'),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
