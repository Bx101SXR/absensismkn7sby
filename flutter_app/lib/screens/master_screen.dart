import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/models/user.dart';
import 'package:sihadir_mobile/utils/app_theme.dart';
import 'package:sihadir_mobile/widgets/widgets.dart';

class MasterScreen extends StatefulWidget {
  const MasterScreen({super.key});

  @override
  State<MasterScreen> createState() => _MasterScreenState();
}

class _MasterScreenState extends State<MasterScreen> with SingleTickerProviderStateMixin {
  final _api = ApiService();
  late TabController _tabController;
  int _selectedIndex = 0; // 0=siswa, 1=kelas, 2=pengguna

  List<Map<String, dynamic>> _siswa = [];
  List<Map<String, dynamic>> _kelas = [];
  List<Map<String, dynamic>> _users = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() => _selectedIndex = _tabController.index);
      }
    });
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final s = await _api.adminList('students');
      final k = await _api.adminList('kelas');
      final u = await _api.adminList('users');
      if (mounted) {
        setState(() {
          _siswa = List<Map<String, dynamic>>.from(s['rows'] ?? []);
          _kelas = List<Map<String, dynamic>>.from(k['rows'] ?? []);
          _users = List<Map<String, dynamic>>.from(u['rows'] ?? []);
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal memuat data master');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addSiswa() async {
    final result = await _showDialogSiswa();
    if (result == null) return;
    try {
      await _api.adminAdd('students', result);
      _loadAll();
      if (mounted) showSuccess(context, 'Siswa berhasil ditambahkan');
    } on ApiException catch (e) {
      if (mounted) showError(context, e.message);
    }
  }

  Future<void> _editSiswa(Map<String, dynamic> row) async {
    final result = await _showDialogSiswa(existing: row);
    if (result == null) return;
    try {
      await _api.adminEdit('students', row['id'], result);
      _loadAll();
      if (mounted) showSuccess(context, 'Siswa berhasil diperbarui');
    } on ApiException catch (e) {
      if (mounted) showError(context, e.message);
    }
  }

  Future<void> _deleteSiswa(String id) async {
    final ok = await _confirm(context, 'Hapus siswa ini?');
    if (!ok) return;
    try {
      await _api.adminDelete('students', id);
      _loadAll();
      if (mounted) showSuccess(context, 'Siswa dihapus');
    } on ApiException catch (e) {
      if (mounted) showError(context, e.message);
    }
  }

  Future<void> _importSiswa() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx'],
      withData: true,
    );
    if (result == null || result.files.single.bytes == null) return;
    try {
      final file = result.files.single;
      final data = await _api.adminImport(file.bytes!, file.name);
      await _loadAll();
      if (mounted) showSuccess(context, 'Berhasil mengimpor ${data['imported'] ?? 0} siswa');
    } on ApiException catch (e) {
      if (mounted) showError(context, e.message);
    }
  }

  Future<void> _addKelas() async {
    final name = TextEditingController();
    final jurusan = TextEditingController();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Tambah Kelas'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama kelas')),
          TextField(controller: jurusan, decoration: const InputDecoration(labelText: 'Jurusan')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, {
              'name': name.text.trim(),
              'jurusan': jurusan.text.trim(),
            }),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    name.dispose();
    jurusan.dispose();
    if (result == null) return;
    try {
      await _api.adminAdd('kelas', result);
      await _loadAll();
      if (mounted) showSuccess(context, 'Kelas berhasil ditambahkan');
    } on ApiException catch (e) {
      if (mounted) showError(context, e.message);
    }
  }

  Future<void> _addUser() async {
    final username = TextEditingController();
    final name = TextEditingController();
    final password = TextEditingController();
    final jurusan = TextEditingController();
    String role = 'guru';
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: const Text('Tambah Pengguna'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: username, decoration: const InputDecoration(labelText: 'Username')),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama')),
              TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Kata sandi')),
              DropdownButtonFormField<String>(
                value: role,
                items: const [
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  DropdownMenuItem(value: 'guru', child: Text('Guru')),
                  DropdownMenuItem(value: 'bk', child: Text('BK')),
                  DropdownMenuItem(value: 'wali', child: Text('Wali')),
                ],
                onChanged: (value) => setDialogState(() => role = value ?? 'guru'),
                decoration: const InputDecoration(labelText: 'Peran'),
              ),
              TextField(controller: jurusan, decoration: const InputDecoration(labelText: 'Jurusan (guru)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, {
                'username': username.text.trim(),
                'name': name.text.trim(),
                'password': password.text,
                'role': role,
                'jurusan': jurusan.text.trim(),
              }),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    username.dispose();
    name.dispose();
    password.dispose();
    jurusan.dispose();
    if (result == null) return;
    try {
      await _api.adminAdd('users', result);
      await _loadAll();
      if (mounted) showSuccess(context, 'Pengguna berhasil ditambahkan');
    } on ApiException catch (e) {
      if (mounted) showError(context, e.message);
    }
  }

  Future<Map<String, dynamic>?> _showDialogSiswa({Map<String, dynamic>? existing}) async {
    final nisCtrl = TextEditingController(text: existing?['nis'] ?? '');
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final kelasCtrl = TextEditingController(text: existing?['kelas'] ?? '');
    final jurusanCtrl = TextEditingController(text: existing?['jurusan'] ?? '');
    final absenCtrl = TextEditingController(text: existing?['absen_no'] ?? '');
    final waliCtrl = TextEditingController(text: existing?['wali_name'] ?? '');
    final hpCtrl = TextEditingController(text: existing?['wali_phone'] ?? '');
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(existing == null ? 'Tambah Siswa' : 'Edit Siswa'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(nisCtrl, 'NIS'),
              const SizedBox(height: 8),
              _field(nameCtrl, 'Nama'),
              const SizedBox(height: 8),
              _field(kelasCtrl, 'Kelas'),
              const SizedBox(height: 8),
              _field(jurusanCtrl, 'Jurusan'),
              const SizedBox(height: 8),
              _field(absenCtrl, 'No. Absen'),
              const SizedBox(height: 8),
              _field(waliCtrl, 'Nama Wali'),
              const SizedBox(height: 8),
              _field(hpCtrl, 'HP Wali'),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, {
              'nis': nisCtrl.text.trim(),
              'name': nameCtrl.text.trim(),
              'kelas': kelasCtrl.text.trim(),
              'jurusan': jurusanCtrl.text.trim(),
              'absen_no': absenCtrl.text.trim(),
              'wali_name': waliCtrl.text.trim(),
              'wali_phone': hpCtrl.text.trim(),
            }),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController c, String label) {
    return TextField(controller: c, decoration: InputDecoration(labelText: label));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingWidget(message: 'Memuat data master...');
    if (_error != null) return ErrorCard(message: _error!, onRetry: _loadAll);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Master Data'),
        actions: [
          IconButton(
            onPressed: _importSiswa,
            icon: const Icon(Icons.upload_file),
            tooltip: 'Impor siswa CSV/XLSX',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.people), text: 'Siswa'),
            Tab(icon: Icon(Icons.class_), text: 'Kelas'),
            Tab(icon: Icon(Icons.person_outline), text: 'Pengguna'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildSiswaTab(),
          _buildKelasTab(),
          _buildUsersTab(),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          if (_selectedIndex == 0) {
            _addSiswa();
          } else if (_selectedIndex == 1) {
            _addKelas();
          } else {
            _addUser();
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildSiswaTab() {
    return ListView.builder(
      itemCount: _siswa.length,
      itemBuilder: (_, i) {
        final r = _siswa[i];
        return ListTile(
          leading: const Icon(Icons.person, color: AppTheme.primary),
          title: Text(r['name'] ?? '-'),
          subtitle: Text('${r['kelas']} • NIS ${r['nis']}'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.edit, color: Colors.blue),
                onPressed: () => _editSiswa(r),
              ),
              IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () => _deleteSiswa(r['id']),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildKelasTab() {
    return ListView.builder(
      itemCount: _kelas.length,
      itemBuilder: (_, i) {
        final r = _kelas[i];
        return ListTile(
          leading: const Icon(Icons.class_, color: AppTheme.primary),
          title: Text(r['name'] ?? '-'),
          subtitle: Text(r['jurusan'] ?? '-'),
          trailing: IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: () async {
              final ok = await _confirm(context, 'Hapus kelas ini?');
              if (!ok) return;
              await _api.adminDelete('kelas', r['id']);
              await _loadAll();
            },
          ),
        );
      },
    );
  }

  Widget _buildUsersTab() {
    return ListView.builder(
      itemCount: _users.length,
      itemBuilder: (_, i) {
        final r = _users[i];
        return ListTile(
          leading: const Icon(Icons.person_outline, color: AppTheme.primary),
          title: Text(r['name'] ?? '-'),
          subtitle: Text('${r['username']} (${r['role']})'),
          trailing: IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: () async {
              final ok = await _confirm(context, 'Hapus pengguna ini?');
              if (!ok) return;
              try {
                await _api.adminDelete('users', r['id']);
                await _loadAll();
                if (mounted) showSuccess(context, 'Pengguna dihapus');
              } on ApiException catch (e) {
                if (mounted) showError(context, e.message);
              }
            },
          ),
        );
      },
    );
  }
}

void showSuccess(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), backgroundColor: AppTheme.accent),
  );
}

void showError(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), backgroundColor: AppTheme.danger),
  );
}

Future<bool> _confirm(BuildContext context, String msg) async {
  return await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Konfirmasi'),
          content: Text(msg),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Hapus'),
            ),
          ],
        ),
      ) ??
      false;
}
