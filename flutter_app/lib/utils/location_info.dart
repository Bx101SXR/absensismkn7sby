class LocationInfo {
  final double latitude;
  final double longitude;
  final double accuracy;
  final DateTime timestamp;

  LocationInfo({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.timestamp,
  });
}

class AppConstants {
  static const double minAccuracy = 200.0; // meters
  static const Duration locationTimeout = Duration(seconds: 30);
}
