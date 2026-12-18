import 'package:flutter/material.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/models/user.dart';

class DeviceRegisterScreen extends StatefulWidget {
  const DeviceRegisterScreen({super.key});

  @override
  State<DeviceRegisterScreen> createState() => _DeviceRegisterScreenState();
}

class _DeviceRegisterScreenState extends State<DeviceRegisterScreen> {
  final ApiService _api = ApiService();
  final _deviceIdController = TextEditingController();
  bool _loading = false;
  bool _checkingDevice = false;
  String? _error;
  String? _message;
  bool _messageIsError = false;
  List<Map<String, dynamic>> _kelasList = [];
  List<Map<String, dynamic>> _siswaList = [];
  String? _selectedKelas;
  String? _selectedStudentId;
  String? _selectedStudentName;

  @override
  void initState() {
    super.initState();
    _loadKelas();
  }

  Future<void> _loadKelas() async {
    try {
      final result = await _api.getKelas();
      if (result['ok'] == true && mounted) {
        setState(() {
          _kelasList = List<Map<String, dynamic>>.from(result['kelas'] as List);
        });
      }
    } catch (e) {
      setState(() => _error = 'Gagal memuat daftar kelas');
    }
  }

  Future<void> _loadSiswa(String kelas) async {
    setState(() {
      _siswaList = [];
      _selectedStudentId = null;
      _selectedStudentName = null;
    });
    try {
      final result = await _api.getSiswaByKelas(kelas);
      if (result['ok'] == true && mounted) {
        setState(() {
          _siswaList = List<Map<String, dynamic>>.from(result['siswa'] as List);
        });
      }
    } catch (e) {
      setState(() => _error = 'Gagal memuat daftar siswa');
    }
  }

  Future<void> _register() async {
    if (_deviceIdController.text.trim().isEmpty) {
      setState(() => _error = 'Masukkan ID perangkat');
      return;
    }
    if (_selectedStudentId == null) {
      setState(() => _error = 'Pilih siswa');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });

    try {
      final result = await _api.registerDevice(
        _deviceIdController.text.trim(),
        _selectedStudentId!,
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Perangkat terdaftar atas nama ${result['student']['name']}';
          _messageIsError = false;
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
        title: const Text('Daftarkan Perangkat'),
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
              'Konfirmasi Identitas',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Hubungkan perangkat ini dengan data siswa untuk absensi.',
              style: TextStyle(color: Color(0xFF757575), fontSize: 14),
            ),
            const SizedBox(height: 24),

            TextField(
              controller: _deviceIdController,
              decoration: const InputDecoration(
                labelText: 'ID Perangkat',
                hintText: 'Masukkan ID unik perangkat (min 8 karakter)',
                prefixIcon: Icon(Icons.device_unknown),
              ),
            ),
            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              value: _selectedKelas,
              decoration: const InputDecoration(
                labelText: 'Pilih Kelas',
                prefixIcon: Icon(Icons.class_),
              ),
              items: _kelasList.map((k) {
                return DropdownMenuItem(
                  value: k['name'] as String?,
                  child: Text(k['name'] as String),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _selectedKelas = val;
                    _selectedStudentId = null;
                    _selectedStudentName = null;
                  });
                  _loadSiswa(val);
                }
              },
            ),
            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              value: _selectedStudentId,
              decoration: const InputDecoration(
                labelText: 'Pilih Siswa',
                prefixIcon: Icon(Icons.person),
              ),
              items: _siswaList.map((s) {
                return DropdownMenuItem(
                  value: s['id'] as String?,
                  child: Text('${s['name']} (${s['absen_no']})'),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) {
                  final s = _siswaList.firstWhere((x) => x['id'] == val);
                  setState(() {
                    _selectedStudentId = val;
                    _selectedStudentName = s['name'] as String?;
                  });
                }
              },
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
                onPressed: _loading ? null : _register,
                icon: _loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.person_add),
                label: Text(_loading ? 'Mendaftarkan...' : 'Daftarkan Perangkat'),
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
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _deviceIdController.dispose();
    super.dispose();
  }
}
