class RekapRow {
  final String nis;
  final String name;
  final String kelas;
  final String jurusan;
  final String status;
  final String jam;

  RekapRow({
    required this.nis,
    required this.name,
    required this.kelas,
    required this.jurusan,
    required this.status,
    required this.jam,
  });

  factory RekapRow.fromJson(Map<String, dynamic> json) {
    return RekapRow(
      nis: json['nis'] as String? ?? '',
      name: json['name'] as String? ?? '',
      kelas: json['kelas'] as String? ?? '',
      jurusan: json['jurusan'] as String? ?? '',
      status: json['status'] as String? ?? '',
      jam: json['jam'] as String? ?? '-',
    );
  }
}

class RekapSummary {
  final Map<String, int> items;

  RekapSummary({required this.items});

  factory RekapSummary.fromJson(Map<String, dynamic> json) {
    final map = <String, int>{};
    json.forEach((k, v) {
      if (v is int) map[k] = v;
      if (v is String) map[k] = int.tryParse(v) ?? 0;
    });
    return RekapSummary(items: map);
  }
}

class RekapResult {
  final String date;
  final List<RekapRow> rows;
  final RekapSummary summary;
  final List<String> kelasList;
  final List<String> jurusanList;
  final String role;
  final String? myJurusan;

  RekapResult({
    required this.date,
    required this.rows,
    required this.summary,
    required this.kelasList,
    required this.jurusanList,
    required this.role,
    this.myJurusan,
  });

  factory RekapResult.fromJson(Map<String, dynamic> json) {
    return RekapResult(
      date: json['date'] as String,
      rows: (json['rows'] as List? ?? [])
          .map((e) => RekapRow.fromJson(e as Map<String, dynamic>))
          .toList(),
      summary: RekapSummary.fromJson(
        (json['summary'] as Map? ?? {}).cast<String, dynamic>(),
      ),
      kelasList: List<String>.from(json['kelas'] as List? ?? []),
      jurusanList: List<String>.from(json['jurusan'] as List? ?? []),
      role: json['role'] as String? ?? '',
      myJurusan: json['my_jurusan'] as String?,
    );
  }
}
