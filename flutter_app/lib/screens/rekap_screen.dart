import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/models/rekap_model.dart';
import 'package:sihadir_mobile/utils/app_theme.dart';
import 'package:sihadir_mobile/widgets/widgets.dart';

class RekapScreen extends StatefulWidget {
  const RekapScreen({super.key});

  @override
  State<RekapScreen> createState() => _RekapScreenState();
}

class _RekapScreenState extends State<RekapScreen> {
  final _api = ApiService();
  bool _loading = false;
  String? _error;
  RekapResult? _rekap;

  DateTime? _selectedDate;
  String? _selectedKelas;
  String? _selectedJurusan;
  bool _onlyLate = false;
  List<String> _kelasList = [];
  List<String> _jurusanList = [];

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _api.getRekap(
        date: _selectedDate != null
            ? DateFormat('yyyy-MM-dd').format(_selectedDate!)
            : null,
        kelas: _selectedKelas,
        jurusan: _selectedJurusan,
        terlambat: _onlyLate,
      );
      if (mounted) {
        setState(() {
          _rekap = result;
          _kelasList = result.kelasList;
          _jurusanList = result.jurusanList;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal memuat rekap');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
      _load();
    }
  }

  Future<void> _export(String format) async {
    if (_selectedDate == null) return;
    setState(() => _loading = true);
    try {
      final bytes = await _api.exportRekap(
        format: format,
        date: DateFormat('yyyy-MM-dd').format(_selectedDate!),
        kelas: _selectedKelas,
        jurusan: _selectedJurusan,
      );
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Rekap diekspor sebagai $format (${bytes.length} bytes)')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal ekspor: ${e.message}'), backgroundColor: AppTheme.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LoadingWidget(message: 'Memuat rekap...');
    if (_error != null) return ErrorCard(message: _error!, onRetry: _load);

    final rows = _rekap?.rows ?? [];
    final summary = _rekap?.summary.items ?? {};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rekap Absensi'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilter,
          ),
          IconButton(
            icon: const Icon(Icons.file_download),
            onPressed: () => _export('xlsx'),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSummaryCard(summary),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('Tidak ada data absensi'))
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      return ListTile(
                        leading: CircleAvatar(
                          child: Text(r.nis.isNotEmpty ? r.nis.substring(0, 2) : '?'),
                        ),
                        title: Text(r.name),
                        subtitle: Text('${r.kelas} • ${r.jurusan}'),
                        trailing: Chip(
                          label: Text(r.status,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              )),
                          backgroundColor: _statusColor(r.status),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: _selectedDate != null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton(
                  heroTag: 'xlsx',
                  onPressed: () => _export('xlsx'),
                  child: const Icon(Icons.table_view),
                ),
                const SizedBox(height: 12),
                FloatingActionButton(
                  heroTag: 'pdf',
                  onPressed: () => _export('pdf'),
                  child: const Icon(Icons.picture_as_pdf),
                ),
              ],
            )
          : null,
    );
  }

  Widget _buildSummaryCard(Map<String, int> summary) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ringkasan',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              children: summary.entries.map((e) {
                return Chip(
                  label: Text('${e.key}: ${e.value}'),
                  backgroundColor: _statusColor(e.key).withOpacity(0.2),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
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

  void _showFilter() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: const Text('Tanggal'),
                  trailing: Text(_selectedDate != null
                      ? DateFormat('dd MMM yyyy').format(_selectedDate!)
                      : '-'),
                  onTap: _pickDate,
                ),
                const Divider(),
                DropdownButtonFormField<String>(
                  value: _selectedKelas,
                  decoration: const InputDecoration(labelText: 'Kelas'),
                  items: _kelasList.map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                  onChanged: (v) => setModalState(() => _selectedKelas = v),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedJurusan,
                  decoration: const InputDecoration(labelText: 'Jurusan'),
                  items: _jurusanList.map((j) => DropdownMenuItem(value: j, child: Text(j))).toList(),
                  onChanged: (v) => setModalState(() => _selectedJurusan = v),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  title: const Text('Hanya Terlambat'),
                  value: _onlyLate,
                  onChanged: (v) => setModalState(() => _onlyLate = v ?? false),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          _load();
                        },
                        child: const Text('Terapkan'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setModalState(() {
                            _selectedDate = DateTime.now();
                            _selectedKelas = null;
                            _selectedJurusan = null;
                            _onlyLate = false;
                          });
                        },
                        child: const Text('Reset'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
