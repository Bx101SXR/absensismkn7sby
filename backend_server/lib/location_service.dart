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
}
