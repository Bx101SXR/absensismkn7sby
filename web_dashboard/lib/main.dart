import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'services/dashboard_api.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DashboardApp());
}

class _C {
  static const primary = Color(0xFF0D3B8E);
  static const primaryDark = Color(0xFF092963);
  static const sidebarBg = Color(0xFF0F172A);
  static const bg = Color(0xFFF1F5F9);
  static const border = Color(0xFFE2E8F0);
  static const muted = Color(0xFF64748B);
  static const ok = Color(0xFF16A34A);
  static const okBg = Color(0xFFDCFCE7);
  static const warn = Color(0xFFD97706);
  static const warnBg = Color(0xFFFEF3C7);
  static const err = Color(0xFFDC2626);
  static const errBg = Color(0xFFFEE2E2);
  static const infoBg = Color(0xFFDBEAFE);
}

class DashboardApp extends StatelessWidget {
  const DashboardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SIHADIR Admin & Staff Portal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: _C.primary),
        scaffoldBackgroundColor: _C.bg,
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: _C.border),
          ),
        ),
      ),
      home: const DashboardShell(),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String status;
  const _StatusPill(this.status);

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      'Hadir' || 'ok' || 'terkirim' || 'terkirim (simulasi)' => (_C.okBg, _C.ok),
      'Terlambat' || 'Menunggu' => (_C.warnBg, _C.warn),
      'Izin' || 'Sakit' || 'Disetujui' => (_C.infoBg, _C.primary),
      'Alpa' || 'Ditolak' || 'RUSAK' || 'mati' => (_C.errBg, _C.err),
      _ => (const Color(0xFFE2E8F0), const Color(0xFF475569)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(status, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  final _api = DashboardApi();
  Map<String, dynamic>? _user;
  bool _loading = true;
  String _route = 'rekap';

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final tok = await _api.loadToken();
    if (tok != null) {
      try {
        final r = await _api.getJson('/api/me');
        if (r['ok'] == true) {
          _user = Map<String, dynamic>.from(r['user'] as Map);
          _route = _user!['role'] == 'wali' ? 'wali' : 'rekap';
        }
      } catch (_) {}
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _logout({bool closeDrawer = false}) async {
    if (closeDrawer && mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    await _api.saveToken(null);
    if (mounted) {
      setState(() => _user = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_user == null) {
      return _LoginPage(
        api: _api,
        onLoggedIn: (u) => setState(() {
          _user = u;
          _route = u['role'] == 'wali' ? 'wali' : 'rekap';
        }),
      );
    }

    final role = _user!['role']?.toString() ?? '';
    final menuItems = <(String id, IconData icon, String label)>[
      if (role == 'guru' || role == 'bk' || role == 'admin') ...[
        ('rekap', Icons.dashboard_rounded, 'Dashboard & Rekap'),
        ('izin', Icons.event_note_rounded, 'Izin & Sakit'),
      ],
      if (role == 'guru' || role == 'admin') ('qr', Icons.qr_code_2_rounded, 'QR Absen'),
      if (role == 'admin') ...[
        ('master', Icons.people_alt_rounded, 'Data Master'),
        ('pengaturan', Icons.settings_rounded, 'Pengaturan & QR'),
      ],
      if (role == 'bk' || role == 'admin') ('log', Icons.history_edu_rounded, 'Log & Audit'),
      if (role == 'wali') ('wali', Icons.child_care_rounded, 'Anak Saya'),
    ];

    final currentTitle = menuItems
        .firstWhere(
          (e) => e.$1 == _route,
          orElse: () => menuItems.isEmpty
              ? ('', Icons.dashboard_rounded, 'SIHADIR')
              : menuItems.first,
        )
        .$3;
    final isWide = MediaQuery.of(context).size.width >= 900;

    final sidebar = Container(
      width: 250,
      color: _C.sidebarBg,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _C.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.qr_code_scanner, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SIHADIR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                      Text('SMKN 7 Surabaya', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Color(0xFF1E293B), height: 1),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: menuItems.map((item) {
                final selected = _route == item.$1;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    tileColor: selected ? _C.primary : Colors.transparent,
                    leading: Icon(item.$2, color: selected ? Colors.white : const Color(0xFF94A3B8), size: 20),
                    title: Text(
                      item.$3,
                      style: TextStyle(
                        color: selected ? Colors.white : const Color(0xFFCBD5E1),
                        fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                    onTap: () {
                      setState(() => _route = item.$1);
                      if (!isWide) Navigator.pop(context);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(color: Color(0xFF1E293B), height: 1),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: _C.primary,
                  child: Text(
                    (_user!['name']?.toString() ?? 'U').substring(0, 1).toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _user!['name']?.toString() ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        role.toUpperCase(),
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Keluar',
                  icon: const Icon(Icons.logout, color: Color(0xFFF87171), size: 20),
                  onPressed: () => _logout(closeDrawer: !isWide),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      drawer: isWide ? null : Drawer(child: sidebar),
      body: Row(
        children: [
          if (isWide) sidebar,
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 60,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: BorderSide(color: _C.border)),
                  ),
                  child: Row(
                    children: [
                      if (!isWide)
                        Builder(
                          builder: (ctx) => IconButton(
                            icon: const Icon(Icons.menu),
                            onPressed: () => Scaffold.of(ctx).openDrawer(),
                          ),
                        ),
                      Text(currentTitle, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _C.infoBg,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${_user!['name']} (${role.toUpperCase()})',
                          style: const TextStyle(color: _C.primary, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _C.err,
                          side: const BorderSide(color: _C.errBg),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        icon: const Icon(Icons.logout, size: 16),
                        label: const Text('Keluar'),
                        onPressed: _logout,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: switch (_route) {
                    'rekap' => _RekapPage(api: _api, role: role),
                    'qr' => _QrPage(api: _api, user: _user!),
                    'izin' => _IzinPage(api: _api),
                    'master' => _MasterPage(api: _api),
                    'pengaturan' => _PengaturanPage(api: _api),
                    'log' => _LogPage(api: _api),
                    'wali' => _WaliPage(api: _api),
                    _ => _RekapPage(api: _api, role: role),
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 1. LOGIN PAGE (Tampilan Login Modern & Profesional)
// ============================================================================
class _LoginPage extends StatefulWidget {
  final DashboardApi api;
  final void Function(Map<String, dynamic> user) onLoggedIn;
  const _LoginPage({required this.api, required this.onLoggedIn});

  @override
  State<_LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<_LoginPage> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _err;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = await widget.api.postJson('/api/login', {
        'username': _userCtrl.text.trim(),
        'password': _passCtrl.text,
      });
      if (r['ok'] == true) {
        await widget.api.saveToken(r['token']?.toString());
        widget.onLoggedIn(Map<String, dynamic>.from(r['user'] as Map));
      } else {
        setState(() => _err = r['message']?.toString() ?? 'Login gagal');
      }
    } catch (e) {
      setState(() => _err = 'Tidak dapat terhubung ke server backend. Pastikan server berjalan.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showForgotDialog() async {
    final uname = TextEditingController(text: _userCtrl.text);
    final code = TextEditingController();
    final newPw = TextEditingController();
    bool sent = false;
    String? msg;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Reset Kata Sandi via WhatsApp'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: uname,
                  decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                if (!sent)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        final r = await widget.api.postJson('/api/reset/request', {'username': uname.text});
                        setDlg(() {
                          sent = r['ok'] == true;
                          err = r['ok'] == true ? null : r['message']?.toString();
                          final demo = r['demo_code'];
                          msg = demo != null ? '${r['message']}\nKode Demo: $demo' : r['message']?.toString();
                        });
                      },
                      child: const Text('Kirim Kode Reset'),
                    ),
                  )
                else ...[
                  TextField(
                    controller: code,
                    decoration: const InputDecoration(labelText: 'Kode 6 Digit', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: newPw,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Kata Sandi Baru (min. 6 karakter)', border: OutlineInputBorder()),
                  ),
                ],
                if (msg != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: _C.okBg, borderRadius: BorderRadius.circular(8)),
                    child: Text(msg!, style: const TextStyle(color: _C.ok, fontSize: 13)),
                  ),
                ],
                if (err != null) ...[
                  const SizedBox(height: 10),
                  Text(err!, style: const TextStyle(color: _C.err, fontSize: 13)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
            if (sent)
              FilledButton(
                onPressed: () async {
                  final r = await widget.api.postJson('/api/reset/confirm', {
                    'username': uname.text,
                    'code': code.text,
                    'new_password': newPw.text,
                  });
                  if (r['ok'] == true && ctx.mounted) {
                    Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Kata sandi berhasil diperbarui'), backgroundColor: _C.ok),
                      );
                    }
                  } else {
                    setDlg(() => err = r['message']?.toString());
                  }
                },
                child: const Text('Simpan'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_C.primaryDark, _C.primary, Color(0xFF1E40AF)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Card(
                    elevation: 12,
                    shadowColor: Colors.black38,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: _C.infoBg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(Icons.school_rounded, size: 36, color: _C.primary),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'SIHADIR',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: _C.primary),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Portal Monitoring Absensi · SMKN 7 Surabaya',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: _C.muted, fontSize: 13),
                          ),
                          const SizedBox(height: 24),
                          TextField(
                            controller: _userCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Username',
                              prefixIcon: Icon(Icons.person_outline),
                              border: OutlineInputBorder(),
                            ),
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _passCtrl,
                            obscureText: _obscure,
                            decoration: InputDecoration(
                              labelText: 'Kata Sandi',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                              border: const OutlineInputBorder(),
                            ),
                            onSubmitted: (_) => _submit(),
                          ),
                          if (_err != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(color: _C.errBg, borderRadius: BorderRadius.circular(8)),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline, color: _C.err, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(_err!, style: const TextStyle(color: _C.err, fontSize: 13))),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            height: 48,
                            child: FilledButton(
                              onPressed: _busy ? null : _submit,
                              child: Text(_busy ? 'Memproses...' : 'Masuk', style: const TextStyle(fontSize: 15)),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _showForgotDialog,
                              child: const Text('Lupa kata sandi?'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
    );
  }
}

// ============================================================================
// 2. DASHBOARD & REKAP PAGE
// ============================================================================
class _RekapPage extends StatefulWidget {
  final DashboardApi api;
  final String role;
  const _RekapPage({required this.api, required this.role});

  @override
  State<_RekapPage> createState() => _RekapPageState();
}

class _RekapPageState extends State<_RekapPage> {
  final _dateCtrl = TextEditingController();
  final _monthCtrl = TextEditingController();
  bool _monthlyMode = false;
  String? _selKelas;
  String? _selJurusan;
  bool _onlyLate = false;
  bool _loading = true;
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _monthlyRows = [];
  Map<String, dynamic> _summary = {};
  List<String> _kelasOpts = [];
  List<String> _jurOpts = [];

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _dateCtrl.text =
        '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
    _monthCtrl.text = '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}';
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    if (_monthlyMode) {
      final qp = {
        'month': _monthCtrl.text.trim(),
        if (_selKelas != null) 'kelas': _selKelas!,
        if (_selJurusan != null) 'jurusan': _selJurusan!,
      };
      final r = await widget.api.getJson('/api/rekap/bulanan?${Uri(queryParameters: qp).query}');
      if (!mounted) return;
      setState(() {
        _monthlyRows = List<Map<String, dynamic>>.from(r['rows'] as List? ?? []);
        _loading = false;
      });
      return;
    }
    final qp = {
      'date': _dateCtrl.text.trim(),
      if (_selKelas != null) 'kelas': _selKelas!,
      if (_selJurusan != null) 'jurusan': _selJurusan!,
      if (_onlyLate) 'terlambat': '1',
    };
    final query = Uri(queryParameters: qp).query;
    final r = await widget.api.getJson('/api/rekap?$query');
    if (!mounted) return;
    setState(() {
      _rows = List<Map<String, dynamic>>.from(r['rows'] as List? ?? []);
      _summary = Map<String, dynamic>.from(r['summary'] as Map? ?? {});
      _kelasOpts = List<String>.from(r['kelas'] as List? ?? []);
      _jurOpts = List<String>.from(r['jurusan'] as List? ?? []);
      _loading = false;
    });
  }

  Widget _kpiCard(String label, int count, Color color, IconData icon) {
    return SizedBox(
      width: 190,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: _C.muted, fontSize: 12)),
                  Text('$count', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _kpiCard('Hadir', (_summary['Hadir'] as num?)?.toInt() ?? 0, _C.ok, Icons.check_circle_outline),
              _kpiCard('Terlambat', (_summary['Terlambat'] as num?)?.toInt() ?? 0, _C.warn, Icons.access_time),
              _kpiCard('Izin / Sakit',
                  ((_summary['Izin'] as num?)?.toInt() ?? 0) + ((_summary['Sakit'] as num?)?.toInt() ?? 0),
                  _C.primary, Icons.medical_services_outlined),
              _kpiCard('Alpa', (_summary['Alpa'] as num?)?.toInt() ?? 0, _C.err, Icons.cancel_outlined),
              _kpiCard('Belum Absen', (_summary['Belum Absen'] as num?)?.toInt() ?? 0, _C.muted, Icons.hourglass_empty),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Harian')),
                      ButtonSegment(value: true, label: Text('Bulanan')),
                    ],
                    selected: {_monthlyMode},
                    onSelectionChanged: (v) {
                      setState(() => _monthlyMode = v.first);
                      _load();
                    },
                  ),
                  SizedBox(
                    width: 150,
                    child: TextField(
                      controller: _monthlyMode ? _monthCtrl : _dateCtrl,
                      decoration: InputDecoration(
                        labelText: _monthlyMode ? 'Bulan (YYYY-MM)' : 'Tanggal',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (widget.role != 'guru')
                    SizedBox(
                      width: 150,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _selJurusan,
                        decoration: const InputDecoration(labelText: 'Jurusan', border: OutlineInputBorder(), isDense: true),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Semua')),
                          ..._jurOpts.map((j) => DropdownMenuItem(value: j, child: Text(j))),
                        ],
                        onChanged: (v) {
                          setState(() => _selJurusan = v);
                          _load();
                        },
                      ),
                    ),
                  SizedBox(
                    width: 160,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _selKelas,
                      decoration: const InputDecoration(labelText: 'Kelas', border: OutlineInputBorder(), isDense: true),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Semua')),
                        ..._kelasOpts.map((k) => DropdownMenuItem(value: k, child: Text(k))),
                      ],
                      onChanged: (v) {
                        setState(() => _selKelas = v);
                        _load();
                      },
                    ),
                  ),
                  FilterChip(
                    label: const Text('Hanya Terlambat'),
                    selected: _onlyLate,
                    onSelected: (v) {
                      setState(() => _onlyLate = v);
                      _load();
                    },
                  ),
                  FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh, size: 18), label: const Text('Muat')),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.picture_as_pdf, size: 18),
                    label: const Text('PDF'),
                    onPressed: () async {
                      final bytes = await widget.api.getBytes('/export/rekap.pdf?date=${_dateCtrl.text}');
                      await Printing.sharePdf(bytes: bytes, filename: 'rekap-${_dateCtrl.text}.pdf');
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.table_view, size: 18),
                    label: const Text('Excel'),
                    onPressed: () async {
                      final bytes = await widget.api.getBytes('/export/rekap.xlsx?date=${_dateCtrl.text}');
                      await FilePicker.platform.saveFile(
                        dialogTitle: 'Simpan Excel',
                        fileName: 'rekap-${_dateCtrl.text}.xlsx',
                        bytes: bytes,
                      );
                    },
                  ),
                  if (widget.role == 'admin' || widget.role == 'bk')
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _C.err),
                      icon: const Icon(Icons.warning_amber, size: 18),
                      label: const Text('Proses Alpa'),
                      onPressed: () async {
                        final r = await widget.api.postJson('/api/admin/alpa', {'date': _dateCtrl.text});
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('${r['alpa']} siswa ditandai Alpa & notifikasi WA diproses')),
                        );
                        _load();
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: _loading
                ? const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: _monthlyMode
                        ? DataTable(
                            headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                            columns: const [
                              DataColumn(label: Text('NIS', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Nama Siswa', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Kelas', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Hadir', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Terlambat', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Izin', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Sakit', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataColumn(label: Text('Alpa', style: TextStyle(fontWeight: FontWeight.bold))),
                            ],
                            rows: _monthlyRows
                                .map((r) => DataRow(cells: [
                                      DataCell(Text(r['nis'].toString())),
                                      DataCell(Text(r['name'].toString())),
                                      DataCell(Text(r['kelas'].toString())),
                                      DataCell(Text(r['hadir'].toString())),
                                      DataCell(Text(r['terlambat'].toString())),
                                      DataCell(Text(r['izin'].toString())),
                                      DataCell(Text(r['sakit'].toString())),
                                      DataCell(Text(r['alpa'].toString())),
                                    ]))
                                .toList(),
                          )
                        : DataTable(
                      headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                      columns: const [
                        DataColumn(label: Text('NIS', style: TextStyle(fontWeight: FontWeight.bold))),
                        DataColumn(label: Text('Nama Siswa', style: TextStyle(fontWeight: FontWeight.bold))),
                        DataColumn(label: Text('Kelas', style: TextStyle(fontWeight: FontWeight.bold))),
                        DataColumn(label: Text('Jurusan', style: TextStyle(fontWeight: FontWeight.bold))),
                        DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.bold))),
                        DataColumn(label: Text('Masuk', style: TextStyle(fontWeight: FontWeight.bold))),
                        DataColumn(label: Text('Pulang', style: TextStyle(fontWeight: FontWeight.bold))),
                      ],
                      rows: _rows
                          .map((r) => DataRow(cells: [
                                DataCell(Text(r['nis'].toString())),
                                DataCell(Text(r['name'].toString())),
                                DataCell(Text(r['kelas'].toString())),
                                DataCell(Text(r['jurusan'].toString())),
                                DataCell(_StatusPill(r['status'].toString())),
                                DataCell(Text(r['jam'].toString())),
                                DataCell(Text((r['jam_pulang'] ?? '-').toString())),
                              ]))
                          .toList(),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 3. IZIN & SAKIT PAGE
// ============================================================================
class _IzinPage extends StatefulWidget {
  final DashboardApi api;
  const _IzinPage({required this.api});

  @override
  State<_IzinPage> createState() => _IzinPageState();
}

class _IzinPageState extends State<_IzinPage> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final r = await widget.api.getJson('/api/izin');
    if (!mounted) return;
    setState(() {
      _items = List<Map<String, dynamic>>.from(r['izin'] as List? ?? []);
      _loading = false;
    });
  }

  Future<void> _viewSurat(String id) async {
    try {
      final bytes = await widget.api.getBytes('/api/izin/$id/surat');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Surat Keterangan Sakit', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Flexible(
                  child: InteractiveViewer(
                    child: Image.memory(
                      bytes,
                      errorBuilder: (_, __, ___) => const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Gambar tidak dapat ditampilkan.'),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => _downloadSurat(id),
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text('Unduh'),
                    ),
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal memuat surat: $e')));
    }
  }

  Future<void> _downloadSurat(String id) async {
    try {
      final bytes = await widget.api.getBytes('/api/izin/$id/surat');
      await FilePicker.platform.saveFile(
        dialogTitle: 'Simpan Bukti Surat Sakit',
        fileName: 'surat-sakit-$id.jpg',
        bytes: bytes,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal mengunduh: $e')));
    }
  }

  Future<void> _purgeRiwayat() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Riwayat Izin/Sakit'),
        content: const Text(
          'Menghapus semua pengajuan yang SUDAH diputuskan (Disetujui/Ditolak) beserta '
          'foto suratnya dari server. Pengajuan yang masih "Menunggu" tetap ada.\n\n'
          'Unduh dulu bukti surat yang Anda butuhkan sebelum menghapus — tindakan ini '
          'tidak bisa dibatalkan.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _C.err),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final r = await widget.api.postJson('/api/izin/purge', {});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r['message']?.toString() ?? 'Riwayat dihapus.')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal menghapus: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Flexible(
                    child: Text('Daftar Pengajuan Izin & Sakit',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _purgeRiwayat,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 18, color: _C.err),
                        label: const Text('Hapus Riwayat', style: TextStyle(color: _C.err)),
                      ),
                      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
              else if (_items.isEmpty)
                const Padding(padding: EdgeInsets.all(24), child: Text('Belum ada pengajuan izin/sakit.', style: TextStyle(color: _C.muted)))
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Tanggal')),
                      DataColumn(label: Text('Siswa')),
                      DataColumn(label: Text('Kelas')),
                      DataColumn(label: Text('Jenis')),
                      DataColumn(label: Text('Alasan')),
                      DataColumn(label: Text('Status')),
                      DataColumn(label: Text('Surat')),
                      DataColumn(label: Text('Aksi')),
                    ],
                    rows: _items.map((r) {
                      final pending = r['status'] == 'Menunggu';
                      return DataRow(cells: [
                        DataCell(Text(r['date'].toString())),
                        DataCell(Text(r['name'].toString())),
                        DataCell(Text(r['kelas'].toString())),
                        DataCell(Text(r['type'].toString())),
                        DataCell(Text(r['reason']?.toString() ?? '-')),
                        DataCell(_StatusPill(r['status'].toString())),
                        DataCell(
                          (r['type'] == 'Sakit' && r['has_attachment'] == true)
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextButton(
                                      onPressed: () => _viewSurat(r['id'].toString()),
                                      child: const Text('Lihat'),
                                    ),
                                    IconButton(
                                      tooltip: 'Unduh bukti',
                                      iconSize: 18,
                                      onPressed: () => _downloadSurat(r['id'].toString()),
                                      icon: const Icon(Icons.download),
                                    ),
                                  ],
                                )
                              : const Text('-'),
                        ),
                        DataCell(pending
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextButton(
                                    onPressed: () async {
                                      await widget.api.putJson('/api/izin/${r['id']}', {'status': 'Disetujui'});
                                      _load();
                                    },
                                    child: const Text('Setujui'),
                                  ),
                                  TextButton(
                                    onPressed: () async {
                                      await widget.api.putJson('/api/izin/${r['id']}', {'status': 'Ditolak'});
                                      _load();
                                    },
                                    child: const Text('Tolak', style: TextStyle(color: _C.err)),
                                  ),
                                ],
                              )
                            : const Text('-')),
                      ]);
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 4. DATA MASTER PAGE (Full Tabs: Siswa, Kelas, Pengguna + Search + CRUD)
// ============================================================================
// ============================================================================
// QR ABSEN PER KELAS (guru terkunci ke kelasnya; admin memilih kelas)
// ============================================================================
class _QrPage extends StatefulWidget {
  final DashboardApi api;
  final Map<String, dynamic> user;
  const _QrPage({required this.api, required this.user});

  @override
  State<_QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<_QrPage> {
  Timer? _timer;
  String _token = '';
  String _kelas = '';
  String _msg = '';
  bool _loading = true;
  List<String> _kelasOpts = [];

  bool get _isAdmin => (widget.user['role']?.toString() ?? '') == 'admin';

  @override
  void initState() {
    super.initState();
    _init();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    if (_isAdmin) {
      try {
        final r = await widget.api.getJson('/api/rekap');
        _kelasOpts = List<String>.from(r['kelas'] as List? ?? []);
        if (_kelasOpts.isNotEmpty) _kelas = _kelasOpts.first;
      } catch (_) {}
    } else {
      _kelas = widget.user['kelas']?.toString() ?? '';
    }
    await _poll();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _poll() async {
    try {
      final r = _isAdmin
          ? await widget.api.getJson('/api/admin/qr?kelas=${Uri.encodeQueryComponent(_kelas)}')
          : await widget.api.getJson('/api/guru/qr');
      final tok = r['qr_token']?.toString() ?? '';
      final k = r['kelas']?.toString() ?? _kelas;
      final ok = r['ok'] != false;
      if (mounted) {
        setState(() {
          _msg = ok ? '' : (r['message']?.toString() ?? 'Gagal memuat QR');
          if (tok.isNotEmpty) _token = tok;
          if (k.isNotEmpty) _kelas = k;
        });
      }
    } catch (_) {}
  }

  Future<void> _regenerate() async {
    try {
      final r = _isAdmin
          ? await widget.api.postJson('/api/admin/qr/regenerate', {'kelas': _kelas})
          : await widget.api.postJson('/api/guru/qr/regenerate', {});
      final tok = r['qr_token']?.toString() ?? '';
      if (mounted && tok.isNotEmpty) setState(() => _token = tok);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    // Guru tanpa kelas / pesan error dari server.
    if (!_isAdmin && _kelas.isEmpty || (_msg.isNotEmpty && _token.isEmpty)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, size: 48, color: _C.warn),
              const SizedBox(height: 12),
              Text(
                _msg.isNotEmpty
                    ? _msg
                    : 'Akun Anda belum ditautkan ke kelas. Minta admin mengatur kelas Anda di menu Data Master → Pengguna & Peran.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('QR Absen Kelas',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text('Tampilkan ke siswa untuk dipindai saat absen',
                      style: TextStyle(color: Colors.grey)),
                  const SizedBox(height: 16),
                  if (_isAdmin)
                    DropdownButtonFormField<String>(
                      value: _kelasOpts.contains(_kelas) ? _kelas : null,
                      decoration: const InputDecoration(
                        labelText: 'Pilih Kelas',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: _kelasOpts
                          .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                          .toList(),
                      onChanged: (v) async {
                        if (v == null) return;
                        setState(() {
                          _kelas = v;
                          _token = '';
                        });
                        await _poll();
                      },
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: _C.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('Kelas: $_kelas',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                  const SizedBox(height: 20),
                  if (_token.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      color: Colors.white,
                      child: QrImageView(data: _token, size: 240, backgroundColor: Colors.white),
                    )
                  else
                    const SizedBox(
                      height: 240,
                      child: Center(child: Text('QR belum tersedia')),
                    ),
                  const SizedBox(height: 16),
                  Text('Kelas $_kelas',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  const Text(
                    'QR berganti otomatis tiap siswa berhasil absen. Kelas lain punya QR sendiri, jadi tidak saling mengganggu.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: const Text('Perbarui QR manual'),
                    onPressed: _regenerate,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MasterPage extends StatefulWidget {
  final DashboardApi api;
  const _MasterPage({required this.api});

  @override
  State<_MasterPage> createState() => _MasterPageState();
}

class _MasterPageState extends State<_MasterPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _kelas = [];
  List<Map<String, dynamic>> _users = [];
  String _search = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final s = await widget.api.getJson('/api/admin/students');
    final k = await widget.api.getJson('/api/admin/kelas');
    final u = await widget.api.getJson('/api/admin/users');
    if (!mounted) return;
    setState(() {
      _students = List<Map<String, dynamic>>.from(s['rows'] as List? ?? []);
      _kelas = List<Map<String, dynamic>>.from(k['rows'] as List? ?? []);
      _users = List<Map<String, dynamic>>.from(u['rows'] as List? ?? []);
      _loading = false;
    });
  }

  Future<void> _addStudentDialog([Map<String, dynamic>? ex]) async {
    final nis = TextEditingController(text: ex?['nis']?.toString() ?? '');
    final name = TextEditingController(text: ex?['name']?.toString() ?? '');
    final kelas = TextEditingController(text: ex?['kelas']?.toString() ?? '');
    final jur = TextEditingController(text: ex?['jurusan']?.toString() ?? '');
    final absen = TextEditingController(text: ex?['absen_no']?.toString() ?? '');
    final phone = TextEditingController(text: ex?['phone']?.toString() ?? '');
    final waliHp = TextEditingController(text: ex?['wali_phone']?.toString() ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ex == null ? 'Tambah Siswa' : 'Edit Siswa'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nis, decoration: const InputDecoration(labelText: 'NIS', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama Lengkap', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: kelas, decoration: const InputDecoration(labelText: 'Kelas', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: jur, decoration: const InputDecoration(labelText: 'Jurusan', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: absen, decoration: const InputDecoration(labelText: 'No. Absen', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'No. HP Siswa (untuk login)',
                  helperText: 'Opsional. Siswa bisa login pakai NIS atau nomor ini.',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(controller: waliHp, decoration: const InputDecoration(labelText: 'No. WA Wali', border: OutlineInputBorder())),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final data = {
                'nis': nis.text,
                'name': name.text,
                'kelas': kelas.text,
                'jurusan': jur.text,
                'absen_no': absen.text,
                'phone': phone.text,
                'wali_phone': waliHp.text,
              };
              if (ex == null) {
                await widget.api.postJson('/api/admin/students', data);
              } else {
                await widget.api.putJson('/api/admin/students/${ex['id']}', data);
              }
              if (ctx.mounted) Navigator.pop(ctx);
              _loadAll();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _addKelasDialog() async {
    final name = TextEditingController();
    final jur = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Kelas'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama Kelas', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              TextField(controller: jur, decoration: const InputDecoration(labelText: 'Jurusan', border: OutlineInputBorder())),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              await widget.api.postJson('/api/admin/kelas', {'name': name.text, 'jurusan': jur.text});
              if (ctx.mounted) Navigator.pop(ctx);
              _loadAll();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Future<void> _addUserDialog([Map<String, dynamic>? ex]) async {
    final uname = TextEditingController(text: ex?['username']?.toString() ?? '');
    final name = TextEditingController(text: ex?['name']?.toString() ?? '');
    final jur = TextEditingController(text: ex?['jurusan']?.toString() ?? '');
    final kelas = TextEditingController(text: ex?['kelas']?.toString() ?? '');
    final pw = TextEditingController();
    var role = (ex?['role']?.toString() ?? 'guru');
    if (!['guru', 'bk', 'admin'].contains(role)) role = 'guru';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(ex == null ? 'Tambah Pengguna' : 'Edit Pengguna'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: uname,
                  enabled: ex == null,
                  decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama Lengkap', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(labelText: 'Peran', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'guru', child: Text('Guru')),
                    DropdownMenuItem(value: 'bk', child: Text('BK')),
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  ],
                  onChanged: (v) => setD(() => role = v ?? 'guru'),
                ),
                const SizedBox(height: 8),
                TextField(controller: jur, decoration: const InputDecoration(labelText: 'Jurusan (untuk guru/BK)', border: OutlineInputBorder())),
                if (role == 'guru') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: kelas,
                    decoration: const InputDecoration(
                      labelText: 'Kelas yang diabsen (wajib untuk QR)',
                      hintText: 'mis. XI TAV 1',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: pw,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: ex == null ? 'Kata Sandi (min. 6)' : 'Kata Sandi baru (kosongkan bila tetap)',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                final data = <String, dynamic>{
                  'name': name.text,
                  'role': role,
                  'jurusan': jur.text,
                  'kelas': role == 'guru' ? kelas.text.trim() : '',
                };
                if (pw.text.isNotEmpty) data['password'] = pw.text;
                String? err;
                if (ex == null) {
                  data['username'] = uname.text;
                  final r = await widget.api.postJson('/api/admin/users', data);
                  if (r['ok'] == false) err = r['message']?.toString();
                } else {
                  final r = await widget.api.putJson('/api/admin/users/${ex['id']}', data);
                  if (r['ok'] == false) err = r['message']?.toString();
                }
                if (!ctx.mounted) return;
                if (err != null) {
                  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(err)));
                  return;
                }
                Navigator.pop(ctx);
                _loadAll();
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.toLowerCase();
    final filteredStudents = _students
        .where((s) =>
            s['name'].toString().toLowerCase().contains(q) ||
            s['nis'].toString().toLowerCase().contains(q) ||
            s['kelas'].toString().toLowerCase().contains(q))
        .toList();

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Card(
        child: Column(
          children: [
            TabBar(
              controller: _tabs,
              labelColor: _C.primary,
              tabs: const [
                Tab(text: 'Data Siswa'),
                Tab(text: 'Data Kelas'),
                Tab(text: 'Pengguna & Peran'),
              ],
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 260,
                                    child: TextField(
                                      decoration: const InputDecoration(
                                        hintText: 'Cari NIS / Nama / Kelas...',
                                        prefixIcon: Icon(Icons.search),
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                      onChanged: (v) => setState(() => _search = v),
                                    ),
                                  ),
                                  const Spacer(),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.upload_file),
                                    label: const Text('Impor CSV/Excel'),
                                    onPressed: () async {
                                      final pick = await FilePicker.platform.pickFiles(
                                        type: FileType.custom,
                                        allowedExtensions: ['csv', 'xlsx'],
                                        withData: true,
                                      );
                                      if (pick == null || pick.files.first.bytes == null) return;
                                      final f = pick.files.first;
                                      await widget.api.postJson('/api/admin/import', {
                                        'filename': f.name,
                                        'content_base64': base64Encode(f.bytes!),
                                      });
                                      _loadAll();
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.icon(
                                    icon: const Icon(Icons.add),
                                    label: const Text('Tambah Siswa'),
                                    onPressed: () => _addStudentDialog(),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: SingleChildScrollView(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: DataTable(
                                    columns: const [
                                      DataColumn(label: Text('NIS')),
                                      DataColumn(label: Text('Nama')),
                                      DataColumn(label: Text('Kelas')),
                                      DataColumn(label: Text('Jurusan')),
                                      DataColumn(label: Text('Perangkat')),
                                      DataColumn(label: Text('Aksi')),
                                    ],
                                    rows: filteredStudents.map((s) {
                                      final hasDev = (s['device_id']?.toString() ?? '').isNotEmpty;
                                      return DataRow(cells: [
                                        DataCell(Text(s['nis'].toString())),
                                        DataCell(Text(s['name'].toString())),
                                        DataCell(Text(s['kelas'].toString())),
                                        DataCell(Text(s['jurusan'].toString())),
                                        DataCell(_StatusPill(hasDev ? 'Tertaut' : 'Belum')),
                                        DataCell(Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              tooltip: 'Edit',
                                              icon: const Icon(Icons.edit, size: 18),
                                              onPressed: () => _addStudentDialog(s),
                                            ),
                                            if (hasDev)
                                              IconButton(
                                                tooltip: 'Reset Perangkat',
                                                icon: const Icon(Icons.phonelink_erase, size: 18, color: _C.warn),
                                                onPressed: () async {
                                                  await widget.api.putJson('/api/admin/students/${s['id']}', {'reset_device': true});
                                                  _loadAll();
                                                },
                                              ),
                                            IconButton(
                                              tooltip: 'Hapus',
                                              icon: const Icon(Icons.delete, size: 18, color: _C.err),
                                              onPressed: () async {
                                                await widget.api.deleteJson('/api/admin/students/${s['id']}');
                                                _loadAll();
                                              },
                                            ),
                                          ],
                                        )),
                                      ]);
                                    }).toList(),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.icon(
                                  icon: const Icon(Icons.add),
                                  label: const Text('Tambah Kelas'),
                                  onPressed: _addKelasDialog,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ListView.separated(
                                itemCount: _kelas.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final k = _kelas[i];
                                  return ListTile(
                                    title: Text(k['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                                    subtitle: Text('Jurusan: ${k['jurusan']}'),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete, color: _C.err),
                                      onPressed: () async {
                                        await widget.api.deleteJson('/api/admin/kelas/${k['id']}');
                                        _loadAll();
                                      },
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.icon(
                                  icon: const Icon(Icons.person_add),
                                  label: const Text('Tambah Pengguna'),
                                  onPressed: () => _addUserDialog(),
                                ),
                              ),
                            ),
                            Expanded(
                              child: ListView.separated(
                                itemCount: _users.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final u = _users[i];
                                  final isGuru = u['role']?.toString() == 'guru';
                                  final kelas = u['kelas']?.toString() ?? '';
                                  final sub = StringBuffer('Peran: ${u['role']}');
                                  if ((u['jurusan']?.toString() ?? '').isNotEmpty) sub.write(' · ${u['jurusan']}');
                                  if (isGuru) sub.write(kelas.isEmpty ? ' · ⚠ kelas belum diset' : ' · Kelas: $kelas');
                                  return ListTile(
                                    leading: const CircleAvatar(child: Icon(Icons.person)),
                                    title: Text('${u['username']} · ${u['name']}'),
                                    subtitle: Text(sub.toString()),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Edit',
                                          icon: const Icon(Icons.edit, size: 18),
                                          onPressed: () => _addUserDialog(u),
                                        ),
                                        IconButton(
                                          tooltip: 'Hapus',
                                          icon: const Icon(Icons.delete, size: 18, color: _C.err),
                                          onPressed: () async {
                                            await widget.api.deleteJson('/api/admin/users/${u['id']}');
                                            _loadAll();
                                          },
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 5. PENGATURAN, QR, WA, SUPABASE & FAILOVER PAGE
// ============================================================================
class _PengaturanPage extends StatefulWidget {
  final DashboardApi api;
  const _PengaturanPage({required this.api});

  @override
  State<_PengaturanPage> createState() => _PengaturanPageState();
}

class _PengaturanPageState extends State<_PengaturanPage> {
  String _activeNode = '';
  List<Map<String, dynamic>> _nodes = [];
  final _schoolCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  final _radCtrl = TextEditingController();
  final _cutoffCtrl = TextEditingController();
  final _checkoutCtrl = TextEditingController();
  final _workdaysCtrl = TextEditingController();
  String _waProvider = '';
  final _waUrlCtrl = TextEditingController();
  final _waSessionIdCtrl = TextEditingController();
  final _waSessionNameCtrl = TextEditingController();
  final _waConviaPhoneIdCtrl = TextEditingController();
  final _waTokenCtrl = TextEditingController();
  final _sbUrlCtrl = TextEditingController();
  final _sbKeyCtrl = TextEditingController();
  List<Map<String, dynamic>> _holidays = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _schoolCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _radCtrl.dispose();
    _cutoffCtrl.dispose();
    _checkoutCtrl.dispose();
    _workdaysCtrl.dispose();
    _waUrlCtrl.dispose();
    _waSessionIdCtrl.dispose();
    _waSessionNameCtrl.dispose();
    _waConviaPhoneIdCtrl.dispose();
    _waTokenCtrl.dispose();
    _sbUrlCtrl.dispose();
    _sbKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await widget.api.getJson('/api/admin/pengaturan');
    final db = await widget.api.getJson('/api/admin/db');
    final hol = await widget.api.getJson('/api/admin/holidays');
    if (!mounted) return;
    setState(() {
      _schoolCtrl.text = p['school_name']?.toString() ?? '';
      _latCtrl.text = p['school_lat']?.toString() ?? '';
      _lngCtrl.text = p['school_lng']?.toString() ?? '';
      _radCtrl.text = p['radius_m']?.toString() ?? '';
      _cutoffCtrl.text = p['cutoff']?.toString() ?? '';
      _checkoutCtrl.text = p['checkout_time']?.toString() ?? '15:00';
      _workdaysCtrl.text = p['workdays']?.toString() ?? '1,2,3,4,5,6';
      final wp = (p['wa_provider']?.toString() ?? '').trim().toLowerCase();
      _waProvider = const ['', 'openwa', 'baileys', 'convia'].contains(wp) ? wp : '';
      _waUrlCtrl.text = p['wa_gateway_url']?.toString() ?? '';
      _waSessionIdCtrl.text = p['wa_session_id']?.toString() ?? '';
      _waSessionNameCtrl.text = p['wa_session_name']?.toString() ?? '';
      _waConviaPhoneIdCtrl.text = p['wa_convia_phone_id']?.toString() ?? '';
      _waTokenCtrl.text = p['wa_gateway_token']?.toString() ?? '';
      _sbUrlCtrl.text = p['supabase_url']?.toString() ?? '';
      _sbKeyCtrl.text = p['supabase_key']?.toString() ?? '';
      _activeNode = db['active']?.toString() ?? '';
      _nodes = List<Map<String, dynamic>>.from(db['nodes'] as List? ?? []);
      _holidays = List<Map<String, dynamic>>.from(hol['holidays'] as List? ?? []);
    });
  }

  Future<void> _addHolidayDialog() async {
    final dCtrl = TextEditingController();
    final nCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Hari Libur'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: dCtrl,
                decoration: const InputDecoration(labelText: 'Tanggal (YYYY-MM-DD)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nCtrl,
                decoration: const InputDecoration(labelText: 'Keterangan Libur', border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              await widget.api.postJson('/api/admin/holidays', {'date': dCtrl.text, 'name': nCtrl.text});
              if (ctx.mounted) Navigator.pop(ctx);
              _load();
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (ctx, c) {
          final wide = c.maxWidth > 800;
          final left = Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Area Sekolah, WhatsApp & Supabase', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 14),
                  TextField(controller: _schoolCtrl, decoration: const InputDecoration(labelText: 'Nama Sekolah', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: _latCtrl, decoration: const InputDecoration(labelText: 'Latitude', border: OutlineInputBorder()))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _lngCtrl, decoration: const InputDecoration(labelText: 'Longitude', border: OutlineInputBorder()))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: _radCtrl, decoration: const InputDecoration(labelText: 'Radius (m)', border: OutlineInputBorder()))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _cutoffCtrl, decoration: const InputDecoration(labelText: 'Jam Masuk', border: OutlineInputBorder()))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _checkoutCtrl, decoration: const InputDecoration(labelText: 'Jam Pulang', border: OutlineInputBorder()))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _workdaysCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Hari Kerja (1=Sen..7=Min, mis. 1,2,3,4,5,6)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    initialValue: 'OpenWA',
                    enabled: false,
                    decoration: const InputDecoration(labelText: 'Provider WhatsApp Gateway', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _waUrlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'WhatsApp Gateway URL',
                      hintText: 'http://openwa:2785',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _waTokenCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'WhatsApp API Key / Token', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: _sbUrlCtrl, decoration: const InputDecoration(labelText: 'Supabase URL', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(controller: _sbKeyCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Supabase Key', border: OutlineInputBorder())),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () async {
                      await widget.api.putJson('/api/admin/pengaturan', {
                        'school_name': _schoolCtrl.text,
                        'school_lat': _latCtrl.text,
                        'school_lng': _lngCtrl.text,
                        'radius_m': _radCtrl.text,
                        'cutoff': _cutoffCtrl.text,
                        'checkout_time': _checkoutCtrl.text,
                        'workdays': _workdaysCtrl.text,
                        'wa_provider': 'openwa',
                        'wa_session_id': '',
                        'wa_session_name': '',
                        'wa_gateway_url': _waUrlCtrl.text,
                        'wa_gateway_token': _waTokenCtrl.text,
                        'supabase_url': _sbUrlCtrl.text,
                        'supabase_key': _sbKeyCtrl.text,
                      });
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Pengaturan disimpan'), backgroundColor: _C.ok),
                      );
                    },
                    child: const Text('Simpan Pengaturan'),
                  ),
                ],
              ),
            ),
          );

          final right = Column(
            children: [
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Icon(Icons.qr_code_2_rounded, size: 36, color: _C.primary),
                      SizedBox(height: 8),
                      Text('QR Absen Sekarang Per Kelas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      SizedBox(height: 6),
                      Text(
                        'QR absen kini dibuat per kelas supaya beberapa guru dapat mengabsen bersamaan tanpa bentrok. Buka menu "QR Absen" di kiri, lalu pilih kelas untuk menampilkan QR-nya.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: _C.muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Database Multi-Node (Aktif: $_activeNode)', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _nodes.map((n) {
                          final alive = n['alive'] == true;
                          return ActionChip(
                            avatar: Icon(alive ? Icons.check_circle : Icons.cancel, color: alive ? _C.ok : _C.err, size: 18),
                            label: Text('${n['name']}: ${alive ? 'Aktif' : 'Mati'}'),
                            onPressed: () async {
                              await widget.api.postJson('/api/admin/db/toggle', {'node': n['name'], 'down': alive});
                              _load();
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Manajemen Hari Libur', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          FilledButton.icon(
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Tambah'),
                            onPressed: _addHolidayDialog,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_holidays.isEmpty)
                        const Text('Belum ada hari libur terdaftar.', style: TextStyle(color: _C.muted))
                      else
                        ..._holidays.map((h) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text('${h['date']} · ${h['name']}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete, color: _C.err, size: 18),
                                onPressed: () async {
                                  await widget.api.deleteJson('/api/admin/holidays/${h['id']}');
                                  _load();
                                },
                              ),
                            )),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.download, size: 16),
                              label: const Text('Backup JSON'),
                              onPressed: () async {
                                final data = await widget.api.getJson('/api/admin/backup');
                                final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
                                await FilePicker.platform.saveFile(
                                  dialogTitle: 'Simpan Backup SIHADIR',
                                  fileName: 'sihadir-backup.json',
                                  bytes: bytes,
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.restore, size: 16),
                              label: const Text('Restore JSON'),
                              onPressed: () async {
                                final pick = await FilePicker.platform.pickFiles(
                                  type: FileType.custom,
                                  allowedExtensions: ['json'],
                                  withData: true,
                                );
                                if (pick == null || pick.files.first.bytes == null) return;
                                final payload = jsonDecode(utf8.decode(pick.files.first.bytes!)) as Map<String, dynamic>;
                                final res = await widget.api.postJson('/api/admin/restore', payload);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Restore selesai: ${res['restored']} baris dipulihkan')),
                                );
                                _load();
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );

          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                const SizedBox(width: 16),
                Expanded(child: right),
              ],
            );
          }
          return Column(children: [left, const SizedBox(height: 16), right]);
        },
      ),
    );
  }
}

// ============================================================================
// 6. LOG & AUDIT PAGE
// ============================================================================
class _LogPage extends StatefulWidget {
  final DashboardApi api;
  const _LogPage({required this.api});

  @override
  State<_LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<_LogPage> {
  List<Map<String, dynamic>> _rej = [];
  List<Map<String, dynamic>> _notifs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await widget.api.getJson('/api/admin/log');
    if (mounted) {
      setState(() {
        _rej = List<Map<String, dynamic>>.from(r['rejections'] as List? ?? []);
        _notifs = List<Map<String, dynamic>>.from(r['notifs'] as List? ?? []);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Log Penolakan Absensi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (_rej.isEmpty) const Text('Belum ada penolakan.', style: TextStyle(color: _C.muted)),
                  ..._rej.map((x) => ListTile(title: Text('${x['siswa']} · ${x['alasan']}'), subtitle: Text(x['ts'].toString()))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Log Notifikasi WhatsApp', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (_notifs.isEmpty) const Text('Belum ada notifikasi.', style: TextStyle(color: _C.muted)),
                  ..._notifs.map((x) => ListTile(
                        title: Text('${x['siswa']} → ${x['kepada']} (${x['jenis']})'),
                        subtitle: Text('${x['ts']} · ${x['pesan']}'),
                        trailing: _StatusPill(x['status'].toString()),
                      )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 7. ANAK SAYA (WALI MURID) PAGE
// ============================================================================
class _WaliPage extends StatefulWidget {
  final DashboardApi api;
  const _WaliPage({required this.api});

  @override
  State<_WaliPage> createState() => _WaliPageState();
}

class _WaliPageState extends State<_WaliPage> {
  bool _loading = true;
  String? _err;
  Map<String, dynamic>? _siswa;
  List<Map<String, dynamic>> _riwayat = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final r = await widget.api.getJson('/api/wali');
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r['ok'] == true) {
        _siswa = Map<String, dynamic>.from(r['siswa'] as Map);
        _riwayat = List<Map<String, dynamic>>.from(r['riwayat'] as List? ?? []);
        _err = null;
      } else {
        _err = r['message']?.toString() ?? 'Gagal memuat data anak';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: _err != null
              ? Text(_err!, style: const TextStyle(color: _C.err))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Anak Saya: ${_siswa?['name'] ?? '-'} (${_siswa?['kelas'] ?? '-'})',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_riwayat.isEmpty)
                      const Text('Belum ada riwayat kehadiran.', style: TextStyle(color: _C.muted))
                    else
                      ..._riwayat.map((r) {
                        final co = r['checkout_time']?.toString() ?? '';
                        final sub = co.isNotEmpty ? 'Masuk: ${r['time']} · Pulang: $co' : 'Masuk: ${r['time']}';
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(r['date'].toString()),
                          subtitle: Text(sub),
                          trailing: _StatusPill(r['status'].toString()),
                        );
                      }),
                  ],
                ),
        ),
      ),
    );
  }
}
