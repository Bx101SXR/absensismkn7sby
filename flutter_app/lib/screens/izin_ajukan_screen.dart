import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sihadir_mobile/services/api_service.dart';
import 'package:sihadir_mobile/utils/app_theme.dart';
import 'package:sihadir_mobile/widgets/widgets.dart';

class IzinAjukanScreen extends StatefulWidget {
  final String deviceId;
  const IzinAjukanScreen({super.key, required this.deviceId});

  @override
  State<IzinAjukanScreen> createState() => _IzinAjukanScreenState();
}

class _IzinAjukanScreenState extends State<IzinAjukanScreen> {
  final _api = ApiService();
  final _reasonCtrl = TextEditingController();
  bool _loading = false;
  String? _error;
  String? _message;
  bool _messageIsError = false;
  String _selectedType = 'Izin';
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _ajukan() async {
    if (_reasonCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Alasan wajib diisi');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      await _api.ajukanIzin(
        deviceId: widget.deviceId,
        type: _selectedType,
        date: DateFormat('yyyy-MM-dd').format(_selectedDate!),
        reason: _reasonCtrl.text.trim(),
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _message = 'Pengajuan $_selectedType telah dikirim';
          _messageIsError = false;
          _reasonCtrl.clear();
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Gagal mengajukan izin';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajukan Izin / Sakit')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pengajuan Izin atau Sakit',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _selectedType,
              decoration: const InputDecoration(
                labelText: 'Jenis Pengajuan',
                prefixIcon: Icon(Icons.event_note),
              ),
              items: const [
                DropdownMenuItem(value: 'Izin', child: Text('Izin')),
                DropdownMenuItem(value: 'Sakit', child: Text('Sakit')),
              ],
              onChanged: (v) => setState(() => _selectedType = v!),
            ),
            const SizedBox(height: 16),
            ListTile(
              title: const Text('Tanggal'),
              subtitle: Text(DateFormat('dd MMM yyyy').format(_selectedDate!)),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate ?? DateTime.now(),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 30)),
                );
                if (picked != null) setState(() => _selectedDate = picked);
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Alasan',
                prefixIcon: Icon(Icons.note),
              ),
            ),
            const SizedBox(height: 24),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                color: Colors.red.shade50,
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
              const SizedBox(height: 16),
            ],
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _loading ? null : _ajukan,
                icon: _loading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send),
                label: Text(_loading ? 'Mengirim...' : 'Ajukan $_selectedType'),
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 16),
              Card(
                color: _messageIsError ? Colors.red.shade50 : Colors.green.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(_messageIsError ? Icons.error : Icons.check_circle,
                          color: _messageIsError ? Colors.red : Colors.green),
                      const SizedBox(width: 12),
                      Expanded(child: Text(_message!)),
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
