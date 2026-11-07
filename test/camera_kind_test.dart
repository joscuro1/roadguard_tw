import 'package:flutter_test/flutter_test.dart';
import 'package:roadguard_tw/alert/alert_engine.dart';
import 'package:roadguard_tw/data/camera_kind.dart';
import 'package:roadguard_tw/models/camera.dart';
import 'package:roadguard_tw/settings/app_settings.dart';

Camera _cam({
  required CameraSource source,
  String? road,
  CameraKind? kind,
  String direct = '',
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
    direct: direct,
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

  test('full alerts a freeway slow-lane pole and car stays silent', () {
    final slowFreeway = _cam(
      source: CameraSource.npa7320,
      road: '國道一號北向 慢車道',
    );
    expect(cameraFlags(slowFreeway).freeway, isTrue);
    expect(cameraFlags(slowFreeway).slowLane, isTrue);
    expect(cameraAllowed(slowFreeway, VehicleMode.full, false), isTrue);
    expect(cameraAllowed(slowFreeway, VehicleMode.car, false), isFalse);
    expect(cameraAllowed(slowFreeway, VehicleMode.motorcycle, false), isFalse);
  });

  test('外側 is a slow lane and a bare route number is a normal pole', () {
    final outer = _cam(source: CameraSource.npa7320, road: '外側車道');
    final plain = _cam(source: CameraSource.npa7320, road: '台1線 固定桿');
    expect(cameraFlags(outer).slowLane, isTrue);
    expect(cameraAllowed(outer, VehicleMode.car, false), isFalse);
    expect(cameraAllowed(outer, VehicleMode.full, false), isTrue);
    expect(cameraFlags(plain).freeway, isFalse);
    expect(cameraFlags(plain).expressway, isFalse);
    expect(cameraFlags(plain).slowLane, isFalse);
    expect(cameraAllowed(plain, VehicleMode.car, false), isTrue);
  });

  test('each vehicle skips only what its card says', () {
    final connector = _cam(
      source: CameraSource.npa7320,
      road: '高速公路接金福路之高架聯絡道北上（離金福路出口500公尺處)',
    );
    final mouth = _cam(
      source: CameraSource.npa7320,
      road: '三商街高速公路口機慢車專用道往南415公尺處',
    );
    final towardFreeway = _cam(
      source: CameraSource.npa7320,
      road: '中正東路與橫湳路口',
      direct: '往國道二號方向',
    );
    final laneInDirect = _cam(
      source: CameraSource.npa7320,
      road: '台31線近6K處(高鐵北路三段與中正東路二段口)',
      direct: '往高鐵方向(快、慢車道)',
    );
    final express = _cam(source: CameraSource.npa7320, road: '台78線快速公路29k+400m處');
    final fast = _cam(source: CameraSource.npa7320, road: '東大路一段與科園路口(快車道)');

    expect(cameraFlags(connector).freeway, isTrue);
    expect(cameraFlags(mouth).freeway, isFalse);
    expect(cameraFlags(mouth).slowLane, isTrue);
    expect(cameraFlags(towardFreeway).freeway, isFalse);
    expect(cameraFlags(laneInDirect).slowLane, isTrue);

    for (final cam in [connector, mouth, towardFreeway, laneInDirect, express, fast]) {
      expect(cameraAllowed(cam, VehicleMode.full, false), isTrue, reason: cam.road);
    }
    expect(cameraAllowed(connector, VehicleMode.car, false), isTrue);
    expect(cameraAllowed(connector, VehicleMode.motorcycle, false), isFalse);
    expect(cameraAllowed(connector, VehicleMode.scooter, false), isFalse);
    expect(cameraAllowed(mouth, VehicleMode.car, false), isFalse);
    expect(cameraAllowed(mouth, VehicleMode.motorcycle, false), isTrue);
    expect(cameraAllowed(towardFreeway, VehicleMode.motorcycle, false), isTrue);
    expect(cameraAllowed(laneInDirect, VehicleMode.car, false), isFalse);
    expect(cameraAllowed(express, VehicleMode.motorcycle, false), isTrue);
    expect(cameraAllowed(express, VehicleMode.scooter, false), isFalse);
    expect(cameraAllowed(fast, VehicleMode.car, false), isTrue);
    expect(cameraAllowed(fast, VehicleMode.motorcycle, false), isTrue);
    expect(cameraAllowed(fast, VehicleMode.scooter, false), isFalse);
  });

  test('car alerts a normal pole in your direction and not the other way', () {
    const cam = Camera(
      id: 'tai1',
      lat: 24.84,
      lng: 121.01,
      heading: 0,
      bidir: false,
      limitKph: 50,
      road: '台1線中華路',
      city: '新竹縣',
      source: CameraSource.npa7320,
      updatedAt: '2026-10-09',
      direct: '南往北',
      coneDeg: 60,
    );
    final toward = evaluateAlert(
      fix: const GpsFix(
        lat: 24.838,
        lng: 121.01,
        speedKmh: 50,
        heading: 0,
        accuracyM: 8,
        timestamp: 70000,
      ),
      nearby: [cam],
      settings: const AppSettings(vehicleMode: VehicleMode.car, vehicleAsked: true),
      memory: AlertMemory(),
    );
    expect(toward.view.camera?.id, 'tai1');
    final opposite = evaluateAlert(
      fix: const GpsFix(
        lat: 24.842,
        lng: 121.01,
        speedKmh: 50,
        heading: 180,
        accuracyM: 8,
        timestamp: 70000,
      ),
      nearby: [cam],
      settings: const AppSettings(vehicleMode: VehicleMode.car, vehicleAsked: true),
      memory: AlertMemory(),
    );
    expect(opposite.view.camera, isNull);
  });

  test('a mode change does not drop the alert already showing', () {
    final slow = _cam(source: CameraSource.npa7320, road: '國道一號 慢車道');
    final memory = AlertMemory()..approachId = slow.id;
    final result = evaluateAlert(
      fix: const GpsFix(
        lat: 24.998,
        lng: 121.3,
        speedKmh: 50,
        heading: 0,
        accuracyM: 8,
        timestamp: 70000,
      ),
      nearby: [
        Camera(
          id: slow.id,
          lat: 25.0,
          lng: 121.3,
          heading: null,
          bidir: true,
          limitKph: 40,
          road: slow.road,
          city: null,
          source: CameraSource.npa7320,
          updatedAt: '2026-10-09',
        ),
      ],
      settings: const AppSettings(vehicleMode: VehicleMode.car, vehicleAsked: true),
      memory: memory,
    );
    expect(result.view.camera?.id, slow.id);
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

