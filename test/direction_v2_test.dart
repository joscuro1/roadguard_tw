import 'package:flutter_test/flutter_test.dart';
import 'package:roadguard_tw/alert/alert_engine.dart';
import 'package:roadguard_tw/models/camera.dart';
import 'package:roadguard_tw/settings/app_settings.dart';

Camera _cam({
  required String id,
  required double lat,
  required double lng,
  required double? heading,
  required String direct,
  double? cone,
  int limit = 60,
  bool ambiguous = false,
  CameraSource source = CameraSource.npa7320,
  String card = '',
  List<String> reasons = const [],
  int? sourceRow,
  String clusterId = '',
}) {
  return Camera(
    id: id,
    lat: lat,
    lng: lng,
    heading: heading,
    bidir: heading == null,
    limitKph: limit,
    road: id,
    city: '臺中市',
    source: source,
    updatedAt: '2026-10-09',
    direct: direct,
    coneDeg: cone,
    ambiguous: ambiguous,
    cardSource: card,
    reasonCodes: reasons,
    sourceRow: sourceRow,
    clusterId: clusterId,
  );
}

AlertResult _ride(List<Camera> cams, double lat, double lng, double heading) {
  return evaluateAlert(
    fix: GpsFix(
      lat: lat,
      lng: lng,
      speedKmh: 50,
      heading: heading,
      accuracyM: 8,
      timestamp: 70000,
    ),
    nearby: cams,
    settings: const AppSettings(alertDistanceM: 800),
    memory: AlertMemory(),
  );
}

void main() {
  test('環中路 西往東 alerts eastbound and stays quiet westbound', () {
    final cam = _cam(
      id: 'txg83881-39',
      lat: 24.13112,
      lng: 120.62593,
      heading: 90,
      cone: 60,
      direct: '西往東',
      source: CameraSource.taichung83881,
      card: '臺中市 83881',
    );
    final east = _ride([cam], 24.13112, 120.6235, 90);
    expect(east.view.camera?.id, cam.id);
    expect(east.firedBecause, 'match');
    final west = _ride([cam], 24.13112, 120.6283, 270);
    expect(west.view.camera, isNull);
  });

  test('7320 環中路 #1301 alerts southbound only', () {
    final cam = _cam(
      id: 'npa7320-1301',
      lat: 24.12745,
      lng: 120.62967,
      heading: 180,
      cone: 60,
      direct: '北向南',
    );
    final south = _ride([cam], 24.1295, 120.62967, 180);
    expect(south.view.camera?.id, cam.id);
    final north = _ride([cam], 24.1254, 120.62967, 0);
    expect(north.view.camera, isNull);
  });

  test('台3 111.8 and 113.5 are one strip', () {
    final a = _cam(id: 'npa7320-241', lat: 24.52958, lng: 120.916466, heading: 180, cone: 60, direct: '北向南', sourceRow: 241, clusterId: '7320-C02');
    final b = _cam(id: 'npa7320-242', lat: 24.52958, lng: 120.916466, heading: 180, cone: 60, direct: '北向南', sourceRow: 242, clusterId: '7320-C02');
    final result = _ride([a, b], 24.5315, 120.916466, 180);
    expect(result.view.camera?.id, a.id);
  });

  test('collapsed slow-lane pole supplies the lower limit', () {
    final fast = _cam(id: 'npa7320-987', lat: 22.510351, lng: 120.3628, heading: 0, cone: 60, direct: '南向北', limit: 50, sourceRow: 987, clusterId: '7320-C11');
    final slow = _cam(id: 'npa7320-988', lat: 22.510414, lng: 120.36288, heading: 0, cone: 60, direct: '南向北', limit: 40, sourceRow: 988, clusterId: '7320-C11');
    final result = _ride([fast, slow], 22.5084, 120.3628, 0);
    expect(result.view.camera?.id, slow.id);
    expect(result.view.limitKph, 40);
  });

  test('ambiguous direction alerts both ways and notes the pass', () {
    final cam = _cam(
      id: 'amb',
      lat: 24.14,
      lng: 120.64,
      heading: null,
      direct: '南向',
      ambiguous: true,
    );
    expect(cam.passNote, contains('方向未明，雙向提醒'));
    final south = _ride([cam], 24.142, 120.64, 180);
    expect(south.firedBecause, 'ambiguous');
    final north = _ride([cam], 24.138, 120.64, 0);
    expect(north.firedBecause, 'ambiguous');
  });

  test('鳳鼻 still collapses a fixed pole within 250 m', () {
    final section = Camera(
      id: 'hsz-sse-2',
      lat: 24.877896,
      lng: 120.954688,
      heading: null,
      bidir: true,
      limitKph: 60,
      road: '台15線 鳳鼻尾隧道',
      city: '新竹縣',
      source: CameraSource.npa7320,
      updatedAt: '2026-09-26',
      zonePoint: true,
      dedupeM: 250,
    );
    final pole = _cam(id: 'pole', lat: 24.8782, lng: 120.9547, heading: null, direct: '雙向');
    final kept = collapseFengbiStrip([pole, section]);
    expect(kept.map((c) => c.id), ['hsz-sse-2']);
  });
}
