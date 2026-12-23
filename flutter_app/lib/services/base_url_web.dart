import 'dart:html' as html;

/// Default base URL untuk Flutter Web: origin yang sama dengan layanan Dart
/// sehingga panggilan API menjadi same-origin (tanpa masalah CORS).
Future<String> defaultBaseUrl() async => html.window.location.origin;
