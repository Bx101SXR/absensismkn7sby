class SchoolSetting {
  final String schoolName;
  final String schoolLat;
  final String schoolLng;
  final String radiusM;
  final String cutoff;
  final String waProvider;
  final String waUrl;
  final String waToken;
  final String supabaseUrl;
  final String supabaseKey;

  SchoolSetting({
    required this.schoolName,
    required this.schoolLat,
    required this.schoolLng,
    required this.radiusM,
    required this.cutoff,
    required this.waProvider,
    required this.waUrl,
    required this.waToken,
    required this.supabaseUrl,
    required this.supabaseKey,
  });

  factory SchoolSetting.fromJson(Map<String, dynamic> json) {
    return SchoolSetting(
      schoolName: json['school_name'] as String? ?? '',
      schoolLat: json['school_lat'] as String? ?? '',
      schoolLng: json['school_lng'] as String? ?? '',
      radiusM: json['radius_m'] as String? ?? '',
      cutoff: json['cutoff'] as String? ?? '',
      waProvider: json['wa_provider'] as String? ?? '',
      waUrl: json['wa_url'] as String? ?? '',
      waToken: json['wa_token'] as String? ?? '',
      supabaseUrl: json['supabase_url'] as String? ?? '',
      supabaseKey: json['supabase_key'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'school_name': schoolName,
      'school_lat': schoolLat,
      'school_lng': schoolLng,
      'radius_m': radiusM,
      'cutoff': cutoff,
      'wa_provider': waProvider,
      'wa_url': waUrl,
      'wa_token': waToken,
      'supabase_url': supabaseUrl,
      'supabase_key': supabaseKey,
    };
  }
}
