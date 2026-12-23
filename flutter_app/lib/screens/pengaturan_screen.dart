import 'package:flutter/material.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/models/setting_model.dart';
import 'package:sihadir_mobile/utils/app_theme.dart';
import 'package:sihadir_mobile/widgets/widgets.dart';

class PengaturanScreen extends StatefulWidget {
  const PengaturanScreen({super.key});

  @override
  State<PengaturanScreen> createState() => _PengaturanScreenState();
}

class _PengaturanScreenState extends State<PengaturanScreen> {
  final _api = ApiService();
  bool _loading = true;
  bool _saving = false;
  SchoolSetting? _setting;

  final _schoolNameCtrl = TextEditingController();
  final _schoolLatCtrl = TextEditingController();
  final _schoolLngCtrl = TextEditingController();
  final _radiusCtrl = TextEditingController();
  final _cutoffCtrl = TextEditingController();
  final _waProviderCtrl = TextEditingController();
  final _waSessionIdCtrl = TextEditingController();
  final _waSessionNameCtrl = TextEditingController();
  final _waConviaPhoneIdCtrl = TextEditingController();
  final _waUrlCtrl = TextEditingController();
  final _waTokenCtrl = TextEditingController();
  final _supabaseUrlCtrl = TextEditingController();
  final _supabaseKeyCtrl = TextEditingController();

  String? _error;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _schoolNameCtrl.dispose();
    _schoolLatCtrl.dispose();
    _schoolLngCtrl.dispose();
    _radiusCtrl.dispose();
    _cutoffCtrl.dispose();
    _waProviderCtrl.dispose();
    _waSessionIdCtrl.dispose();
    _waSessionNameCtrl.dispose();
    _waConviaPhoneIdCtrl.dispose();
    _waUrlCtrl.dispose();
    _waTokenCtrl.dispose();
    _supabaseUrlCtrl.dispose();
    _supabaseKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result = await _api.getPengaturan();
      if (mounted) {
        setState(() {
          _setting = result;
          _schoolNameCtrl.text = _setting!.schoolName;
          _schoolLatCtrl.text = _setting!.schoolLat;
          _schoolLngCtrl.text = _setting!.schoolLng;
          _radiusCtrl.text = _setting!.radiusM;
          _cutoffCtrl.text = _setting!.cutoff;
          _waProviderCtrl.text = _setting!.waProvider;
          _waSessionIdCtrl.text = _setting!.waSessionId;
          _waSessionNameCtrl.text = _setting!.waSessionName;
          _waConviaPhoneIdCtrl.text = _setting!.waConviaPhoneId;
          _waUrlCtrl.text = _setting!.waUrl;
          _waTokenCtrl.text = _setting!.waToken;
          _supabaseUrlCtrl.text = _setting!.supabaseUrl;
          _supabaseKeyCtrl.text = _setting!.supabaseKey;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal memuat pengaturan');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      final setting = SchoolSetting(
        schoolName: _schoolNameCtrl.text.trim(),
        schoolLat: _schoolLatCtrl.text.trim(),
        schoolLng: _schoolLngCtrl.text.trim(),
        radiusM: _radiusCtrl.text.trim(),
        cutoff: _cutoffCtrl.text.trim(),
        waProvider: _waProviderCtrl.text.trim(),
        waSessionId: _waSessionIdCtrl.text.trim(),
        waSessionName: _waSessionNameCtrl.text.trim(),
        waConviaPhoneId: _waConviaPhoneIdCtrl.text.trim(),
        waUrl: _waUrlCtrl.text.trim(),
        waToken: _waTokenCtrl.text.trim(),
        supabaseUrl: _supabaseUrlCtrl.text.trim(),
        supabaseKey: _supabaseKeyCtrl.text.trim(),
      );
      await _api.putPengaturan(setting);
      if (mounted) {
        setState(() {
          _saving = false;
          _message = 'Pengaturan berhasil disimpan';
          _messageIsError = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Gagal menyimpan pengaturan';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingWidget(message: 'Memuat pengaturan...');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan Sekolah'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save, color: AppTheme.accent),
            onPressed: _saving ? null : _save,
            tooltip: 'Simpan',
          ),
        ],
      ),
      body: _error != null
          ? ErrorCard(message: _error!, onRetry: _load)
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Konfigurasi Sekolah',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  _textField(_schoolNameCtrl, 'Nama Sekolah', Icons.school),
                  const SizedBox(height: 12),
                  _textField(_schoolLatCtrl, 'Latitude Sekolah', Icons.location_on),
                  const SizedBox(height: 12),
                  _textField(_schoolLngCtrl, 'Longitude Sekolah', Icons.map),
                  const SizedBox(height: 12),
                  _textField(_radiusCtrl, 'Radius Area Sekolah (meter)', Icons.location_on),
                  const SizedBox(height: 12),
                  _textField(_cutoffCtrl, 'Batas Jam Masuk (HH:MM)', Icons.access_time),
                  const SizedBox(height: 24),
                  const Text('Gateway WhatsApp (Notifikasi)',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  _textField(_waProviderCtrl, 'Provider (baileys/openwa/convia)', Icons.chat),
                  const SizedBox(height: 12),
                  _textField(_waSessionIdCtrl, 'OpenWA Session ID', Icons.chat_bubble),
                  const SizedBox(height: 12),
                  _textField(_waSessionNameCtrl, 'OpenWA Session Name', Icons.chat_bubble_outline),
                  const SizedBox(height: 12),
                  _textField(_waConviaPhoneIdCtrl, 'Convia Phone Number ID', Icons.phone),
                  const SizedBox(height: 12),
                  _textField(_waUrlCtrl, 'URL Gateway (contoh: http://localhost:2785)', Icons.link),
                  const SizedBox(height: 12),
                  _textField(_waTokenCtrl, 'Token Gateway', Icons.vpn_key),
                  const SizedBox(height: 24),
                  const Text('Supabase',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  _textField(_supabaseUrlCtrl, 'URL Supabase', Icons.cloud),
                  const SizedBox(height: 12),
                  _textField(_supabaseKeyCtrl, 'Kunci API Supabase', Icons.key),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 20, height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save),
                      label: const Text('Simpan Pengaturan'),
                    ),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 16),
                    SuccessCard(message: _message!),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _textField(TextEditingController c, String label, IconData icon) {
    return TextField(
      controller: c,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppTheme.primary),
      ),
    );
  }
}
