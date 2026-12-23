import 'dart:math';

enum DemoLocationMode {
  inSchool,
  outsideSchool,
  custom,
}

class GeoFix {
  final double lat;
  final double lng;
  final double accuracy;
  final bool isMock;

  const GeoFix({
    required this.lat,
    required this.lng,
    this.accuracy = 10.0,
    this.isMock = false,
  });
}

/// Layanan lokasi untuk absensi QR + GPS.
/// Mendukung Mode Demo (di sekolah, di luar area, atau koordinat kustom)
/// agar seluruh skenario radius & anti-fake-GPS dapat diuji di desktop, web, maupun HP.
class LocationService {
  static GeoFix resolveDemoLocation({
    required DemoLocationMode mode,
    required double schoolLat,
    required double schoolLng,
    double? customLat,
    double? customLng,
    double customAccuracy = 10.0,
    bool customMock = false,
  }) {
    switch (mode) {
      case DemoLocationMode.inSchool:
        return GeoFix(lat: schoolLat, lng: schoolLng, accuracy: 10.0);
      case DemoLocationMode.outsideSchool:
        return GeoFix(
          lat: schoolLat + 0.02,
          lng: schoolLng + 0.02,
          accuracy: 10.0,
        );
      case DemoLocationMode.custom:
        return GeoFix(
          lat: customLat ?? schoolLat,
          lng: customLng ?? schoolLng,
          accuracy: customAccuracy,
          isMock: customMock,
        );
    }
  }

  /// Hitung jarak haversine (meter) antara dua titik. Validasi koordinat
  /// agar tidak NaN/Infinity dan dalam rentang -90..90 / -180..180.
  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    for (final v in [lat1, lat2]) {
      if (!v.isFinite || v < -90.0 || v > 90.0) {
        throw ArgumentError('latitude tidak valid: $v');
      }
    }
    for (final v in [lon1, lon2]) {
      if (!v.isFinite || v < -180.0 || v > 180.0) {
        throw ArgumentError('longitude tidak valid: $v');
      }
    }
    const R = 6371000.0;
    final p1 = lat1 * pi / 180;
    final p2 = lat2 * pi / 180;
    final dp = (lat2 - lat1) * pi / 180;
    final dl = (lon2 - lon1) * pi / 180;
    final a = sin(dp / 2) * sin(dp / 2) +
        cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2);
    return 2 * R * asin(sqrt(a));
  }
}
