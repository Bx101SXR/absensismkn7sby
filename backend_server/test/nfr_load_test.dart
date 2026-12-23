import 'dart:io';

import 'package:sihadir_backend/location_service.dart';
import 'package:sihadir_backend/sihadir_service.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late SihadirService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sihadir_nfr_');
    service = await SihadirService.openAt(tempDir.path, demoMode: true);
  });

  tearDown(() async {
    await service.flushNotifications();
    await service.store.closeAll();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('NFR-06: 100 student attendance scans complete under 3000 ms', () async {
    // Siapkan 100 siswa & perangkat terdaftar
    final deviceIds = <String>[];
    for (var i = 1; i <= 100; i++) {
      final addRes = await service.addEntity('students', {
        'nis': '90${i.toString().padLeft(3, '0')}',
        'name': 'Siswa Uji $i',
        'kelas': 'X RPL 1',
        'jurusan': 'RPL',
        'absen_no': '$i',
      });
      expect(addRes.ok, isTrue);
      final dev = 'nfr-dev-${i.toString().padLeft(4, '0')}';
      final reg = await service.registerDevice(
        deviceId: dev,
        kelas: 'X RPL 1',
        absenNo: '$i',
        nis: '90${i.toString().padLeft(3, '0')}',
      );
      expect(reg.ok, isTrue);
      deviceIds.add(dev);
    }

    service.nowOverride = DateTime(2026, 12, 23, 6, 45, 0);
    final sw = Stopwatch()..start();

    for (final dev in deviceIds) {
      final qr = await service.ensureQrToken();
      final res = await service.submitAbsen(
        deviceId: dev,
        qr: qr,
        geo: const GeoFix(lat: -7.2575, lng: 112.7521),
      );
      expect(res.ok, isTrue);
    }

    sw.stop();
    print('NFR-06 100 scan selesai dalam ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(3000));
  });
}
