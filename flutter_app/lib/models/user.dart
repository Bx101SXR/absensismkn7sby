class User {
  final String id;
  final String username;
  final String name;
  final String role;
  final String? jurusan;

  User({
    required this.id,
    required this.username,
    required this.name,
    required this.role,
    this.jurusan,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as String,
      username: json['username'] as String,
      name: json['name'] as String,
      role: json['role'] as String,
      jurusan: json['jurusan'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'name': name,
      'role': role,
      'jurusan': jurusan,
    };
  }
}

class Student {
  final String id;
  final String nis;
  final String name;
  final String kelas;
  final String jurusan;
  final String? absenNo;
  final String? deviceId;

  Student({
    required this.id,
    required this.nis,
    required this.name,
    required this.kelas,
    required this.jurusan,
    this.absenNo,
    this.deviceId,
  });

  factory Student.fromJson(Map<String, dynamic> json) {
    return Student(
      id: json['id'] as String,
      nis: json['nis'] as String,
      name: json['name'] as String,
      kelas: json['kelas'] as String,
      jurusan: json['jurusan'] as String,
      absenNo: json['absen_no'] as String?,
      deviceId: json['device_id'] as String?,
    );
  }
}

class Kelas {
  final String id;
  final String name;
  final String jurusan;
  final bool active;

  Kelas({
    required this.id,
    required this.name,
    required this.jurusan,
    required this.active,
  });

  factory Kelas.fromJson(Map<String, dynamic> json) {
    return Kelas(
      id: json['id'] as String,
      name: json['name'] as String,
      jurusan: json['jurusan'] as String,
      active: json['active'] == '1' || json['active'] == true,
    );
  }
}

class SchoolConfig {
  final String schoolName;
  final String schoolLat;
  final String schoolLng;
  final String radiusM;
  final String cutoff;

  SchoolConfig({
    required this.schoolName,
    required this.schoolLat,
    required this.schoolLng,
    required this.radiusM,
    required this.cutoff,
  });

  factory SchoolConfig.fromJson(Map<String, dynamic> json) {
    return SchoolConfig(
      schoolName: json['school'] as String,
      schoolLat: json['school_lat'] as String,
      schoolLng: json['school_lng'] as String,
      radiusM: json['radius_m'] as String,
      cutoff: json['cutoff'] as String,
    );
  }
}

class DeviceStatus {
  final bool registered;
  final Student? student;

  DeviceStatus({
    required this.registered,
    this.student,
  });

  factory DeviceStatus.fromJson(Map<String, dynamic> json) {
    return DeviceStatus(
      registered: json['registered'] as bool,
      student: json['student'] != null
          ? Student.fromJson(json['student'] as Map<String, dynamic>)
          : null,
    );
  }
}

class AttendanceResult {
  final bool ok;
  final String result;
  final String? status;
  final String? time;
  final String? message;
  final bool? duplicate;
  final int? distance;
  final int? ms;

  AttendanceResult({
    required this.ok,
    required this.result,
    this.status,
    this.time,
    this.message,
    this.duplicate,
    this.distance,
    this.ms,
  });

  factory AttendanceResult.fromJson(Map<String, dynamic> json) {
    return AttendanceResult(
      ok: json['ok'] as bool,
      result: json['result'] as String,
      status: json['status'] as String?,
      time: json['time'] as String?,
      message: json['message'] as String?,
      duplicate: json['duplicate'] as bool?,
      distance: json['distance'] as int?,
      ms: json['ms'] as int?,
    );
  }
}
