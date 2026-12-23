import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/utils/app_theme.dart';
import 'package:sihadir_mobile/widgets/widgets.dart';

class RiwayatScreen extends StatefulWidget {
  final String deviceId;
  const RiwayatScreen({super.key, required this.deviceId});

  @override
  State<RiwayatScreen> createState() => _RiwayatScreenState();
}

class _RiwayatScreenState extends State<RiwayatScreen> {
  final _api = ApiService();
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _riwayat = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await _api.getRiwayat(widget.deviceId);
      final list = (result['riwayat'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (mounted) {
        setState(() {
          _riwayat = list;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal memuat riwayat');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingWidget(message: 'Memuat riwayat...');
    if (_error != null) return ErrorCard(message: _error!, onRetry: _load);

    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat Absensi Saya')),
      body: _riwayat.isEmpty
          ? const Center(child: Text('Belum ada riwayat absensi'))
          : ListView.builder(
              itemCount: _riwayat.length,
              itemBuilder: (_, i) {
                final r = _riwayat[i];
                return ListTile(
                  leading: CircleAvatar(
                    child: Text(_formatDate(r['date'] ?? '').substring(0, 2)),
                  ),
                  title: Text(r['status'] ?? '-'),
                  subtitle: Text('${r['date'] ?? '-'} ${r['time'] ?? '-'}'),
                  trailing: Chip(
                    label: Text(r['status'] ?? '-',
                        style: const TextStyle(color: Colors.white, fontSize: 12)),
                    backgroundColor: _statusColor(r['status'] ?? '').withOpacity(0.2),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _load,
        child: const Icon(Icons.refresh),
      ),
    );
  }

  String _formatDate(String date) {
    try {
      return DateFormat('dd MMM yyyy').format(DateTime.parse(date));
    } catch (_) {
      return date;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Hadir': return AppTheme.accent;
      case 'Terlambat': return AppTheme.warning;
      case 'Izin': return Colors.blue;
      case 'Sakit': return Colors.orange;
      case 'Alpa': return AppTheme.danger;
      default: return Colors.grey;
    }
  }
}
