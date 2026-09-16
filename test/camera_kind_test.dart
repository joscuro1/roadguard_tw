import 'package:flutter_test/flutter_test.dart';
import 'package:roadguard_tw/alert/alert_engine.dart';
import 'package:roadguard_tw/data/camera_kind.dart';
import 'package:roadguard_tw/models/camera.dart';
import 'package:roadguard_tw/settings/app_settings.dart';

Camera _cam({
  required CameraSource source,
  String? road,
  CameraKind? kind,
}) {
  return Camera(
    id: 't',
    lat: 25.0,
    lng: 121.3,
    heading: null,
    bidir: true,
    limitKph: null,
    road: road,
    city: null,
    source: source,
    updatedAt: '2025-11-28',
    kind: kind,
  );
}

void main() {
  final junction = _cam(
    source: CameraSource.redlight100856,
    road: '國道1號桃園交流道南下入口匝道',
    kind: CameraKind.junction,
  );
  final freeway = _cam(
    source: CameraSource.freeway13940,
    road: '國道一號北向301.5公里',
  );

  test('junction alerts in Full/Car/Motorcycle/Scooter', () {
    for (final mode in VehicleMode.values) {
      expect(cameraAllowed(junction, mode, false), isTrue, reason: mode.name);
    }
  });

  test('junction skipped in elevated-only', () {
    expect(cameraAllowed(junction, VehicleMode.full, true), isFalse);
    expect(cameraAllowed(junction, VehicleMode.car, true), isFalse);
  });

  test('freeway pole rules unchanged', () {
    expect(cameraAllowed(freeway, VehicleMode.full, false), isTrue);
    expect(cameraAllowed(freeway, VehicleMode.motorcycle, false), isFalse);
    expect(cameraAllowed(freeway, VehicleMode.full, true), isTrue);
  });

  test('junction voice says junction camera, speed poles stay speed camera', () {
    const camLat = 25.037337;
    const camLng = 121.296171;
    const riderLat = camLat - 250 / 111320.0;
    final jCam = Camera(
      id: 'j1',
      lat: camLat,
      lng: camLng,
      heading: null,
      bidir: true,
      limitKph: null,
      road: '國道1號桃園交流道南下入口匝道',
      city: null,
      source: CameraSource.redlight100856,
      updatedAt: '2025-11-28',
      kind: CameraKind.junction,
    );
    final jResult = evaluateAlert(
      fix: GpsFix(
        lat: riderLat,
        lng: camLng,
        speedKmh: 40,
        heading: 0,
        accuracyM: 8,
        timestamp: 70000,
      ),
      nearby: [jCam],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(jResult.voice?.kind, 'approach');
    expect(jResult.voice?.text, contains('Junction camera ahead'));
    expect(jResult.voice?.text, isNot(contains('Speed camera')));

    const speedCam = Camera(
      id: 's1',
      lat: 24.805037,
      lng: 120.95555,
      heading: 225,
      bidir: false,
      limitKph: 50,
      road: '經國路二段',
      city: '新竹市',
      source: CameraSource.npa7320,
      updatedAt: '2026-08-29',
    );
    final sResult = evaluateAlert(
      fix: const GpsFix(
        lat: 24.80755,
        lng: 120.95785,
        speedKmh: 58,
        heading: 225,
        accuracyM: 8,
        timestamp: 70000,
      ),
      nearby: [speedCam],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(sResult.voice?.text, contains('Speed camera ahead'));
  });

  test('missing junction heading still alerts with my-direction-only', () {
    const camLat = 25.037337;
    const camLng = 121.296171;
    final riderLat = camLat - 250 / 111320.0;
    final jCam = Camera(
      id: 'j-head',
      lat: camLat,
      lng: camLng,
      heading: null,
      bidir: true,
      limitKph: null,
      road: '國道1號桃園交流道南下入口匝道',
      city: null,
      source: CameraSource.redlight100856,
      updatedAt: '2025-11-28',
      kind: CameraKind.junction,
    );
    final result = evaluateAlert(
      fix: GpsFix(
        lat: riderLat,
        lng: camLng,
        speedKmh: 40,
        heading: 0,
        accuracyM: 8,
        timestamp: 70000,
      ),
      nearby: [jCam],
      settings: const AppSettings(myDirectionOnly: true),
      memory: AlertMemory(),
    );
    expect(result.view.camera?.id, 'j-head');
    expect(result.voice?.kind, 'approach');
  });
}

