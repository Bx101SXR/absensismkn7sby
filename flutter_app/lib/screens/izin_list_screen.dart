import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/models/leave_model.dart';
import 'package:sihadir_mobile/utils/app_theme.dart';
import 'package:sihadir_mobile/widgets/widgets.dart';

class IzinListScreen extends StatefulWidget {
  const IzinListScreen({super.key});

  @override
  State<IzinListScreen> createState() => _IzinListScreenState();
}

class _IzinListScreenState extends State<IzinListScreen> {
  final _api = ApiService();
  bool _loading = true;
  String? _error;
  List<Leave> _izin = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await _api.getIzinList();
      final list = (result['izin'] as List? ?? [])
          .map((e) => Leave.fromJson(e as Map<String, dynamic>))
          .toList();
      if (mounted) {
        setState(() {
          _izin = list;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal memuat izin');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _decide(Leave item, String status) async {
    try {
      await _api.decideIzin(item.id, status);
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Pengajuan ${item.type} $status')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal: ${e.message}'), backgroundColor: AppTheme.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingWidget(message: 'Memuat pengajuan izin...');
    if (_error != null) return ErrorCard(message: _error!, onRetry: _load);

    final pending = _izin.where((e) => e.status == 'Menunggu').toList();
    final decided = _izin.where((e) => e.status != 'Menunggu').toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Pengajuan Izin / Sakit')),
      body: Column(
        children: [
          if (pending.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Menunggu Persetujuan',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: pending.length,
                itemBuilder: (_, i) {
                  final item = pending[i];
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: ListTile(
                      leading: CircleAvatar(child: Text(item.studentId.isNotEmpty ? item.studentId.substring(0, 2) : '?')),
                      title: Text(item.studentName ?? '-'),
                      subtitle: Text('${item.studentKelas ?? '-'} • ${item.type} • ${item.date}'),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton(
                            onPressed: () => _decide(item, 'Disetujui'),
                            child: const Text('Setujui'),
                          ),
                          const SizedBox(height: 6),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
                            onPressed: () => _decide(item, 'Ditolak'),
                            child: const Text('Tolak'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          if (decided.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Riwayat',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: decided.length,
                itemBuilder: (_, i) {
                  final item = decided[i];
                  return ListTile(
                    leading: CircleAvatar(child: Text(item.studentId.isNotEmpty ? item.studentId.substring(0, 2) : '?')),
                    title: Text(item.studentName ?? '-'),
                    subtitle: Text('${item.type} • ${item.date} • ${item.reason}'),
                    trailing: Chip(
                      label: Text(item.status,
                          style: const TextStyle(color: Colors.white, fontSize: 12)),
                      backgroundColor: item.status == 'Disetujui'
                          ? AppTheme.accent
                          : AppTheme.danger,
                    ),
                  );
                },
              ),
            ),
          ],
          if (_izin.isEmpty) const Center(child: Text('Tidak ada pengajuan izin')),
        ],
      ),
      floatingActionButton: FloatingActionButton(onPressed: _load, child: const Icon(Icons.refresh)),
    );
  }
}
