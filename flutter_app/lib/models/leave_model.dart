class Leave {
  final String id;
  final String studentId;
  final String date;
  final String type; // 'Izin' | 'Sakit'
  final String reason;
  final String status; // 'Menunggu' | 'Disetujui' | 'Ditolak'
  final String? decidedBy;
  final String? studentName;
  final String? studentKelas;

  Leave({
    required this.id,
    required this.studentId,
    required this.date,
    required this.type,
    required this.reason,
    required this.status,
    this.decidedBy,
    this.studentName,
    this.studentKelas,
  });

  factory Leave.fromJson(Map<String, dynamic> json) {
    return Leave(
      id: json['id'] as String,
      studentId: json['student_id'] as String? ?? '',
      date: json['date'] as String,
      type: json['type'] as String,
      reason: json['reason'] as String? ?? '',
      status: json['status'] as String,
      decidedBy: json['decided_by'] as String?,
      studentName: json['name'] as String?,
      studentKelas: json['kelas'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'student_id': studentId,
      'date': date,
      'type': type,
      'reason': reason,
      'status': status,
      'decided_by': decidedBy,
    };
  }
}

class LeaveRequest {
  final String type;
  final String date;
  final String reason;

  LeaveRequest({required this.type, required this.date, required this.reason});

  Map<String, dynamic> toJson() {
    return {'type': type, 'date': date, 'reason': reason};
  }
}

class LeaveDecision {
  final String status; // 'Disetujui' | 'Ditolak'

  LeaveDecision({required this.status});

  Map<String, dynamic> toJson() {
    return {'status': status};
  }
}
