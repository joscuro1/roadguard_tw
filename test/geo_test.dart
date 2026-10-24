import 'package:flutter_test/flutter_test.dart';
import 'package:roadguard_tw/alert/alert_engine.dart';
import 'package:roadguard_tw/data/geo.dart';
import 'package:roadguard_tw/models/camera.dart';
import 'package:roadguard_tw/settings/app_settings.dart';

double _north(double lat, double meters) => lat + meters / 111320.0;

void main() {
  test('haversine Jingguo approach is a few hundred metres', () {
    final d = haversineM(24.80755, 120.95785, 24.805037, 120.95555);
    expect(d, greaterThan(200));
    expect(d, lessThan(500));
  });

  test('ahead camera within 500 m speaks approach', () {
    const cam = Camera(
      id: 'test',
      lat: 24.805037,
      lng: 120.95555,
      heading: 225,
      bidir: false,
      limitKph: 50,
      road: '經國路二段、延平路一段口',
      city: '新竹市',
      source: CameraSource.npa7320,
      updatedAt: '2026-08-29',
    );
    final result = evaluateAlert(
      fix: const GpsFix(
        lat: 24.80755,
        lng: 120.95785,
        speedKmh: 58,
        heading: 225,
        accuracyM: 8,
        timestamp: 70000,
      ),
      nearby: [cam],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(result.view.camera?.id, 'test');
    expect(result.view.limitKph, 50);
    expect(result.voice?.kind, 'approach');
  });

  test('stabilizeSpeed clamps bed jitter', () {
    expect(stabilizeSpeed(3.4), 0);
    expect(stabilizeSpeed(88, accuracyM: 8, movedM: 10, dtSec: 0.4), 88);
    expect(stabilizeSpeed(12, accuracyM: 6, movedM: 0.4, dtSec: 0.4), 0);
    expect(stabilizeSpeed(11), 0);
    expect(stabilizeSpeed(14, accuracyM: 12, movedM: 0.6, dtSec: 0.5), 0);
    expect(stabilizeSpeed(40), 40);
  });

  test('stillness zeros after a few seconds of traffic-light wander', () {
    final t = StillnessTracker();
    const lat = 24.804;
    const lng = 120.99;
    const t0 = 1000000;
    expect(t.next(lat, lng, 14, t0), 14);
    var last = 14.0;
    for (var i = 1; i <= 8; i++) {
      final jitter = ((i % 3) - 1) * 1.5;
      last = t.next(_north(lat, jitter), lng, 11.0 + (i % 3), t0 + i * 400);
    }
    expect(last, 0);
    expect(t.isHeld, isTrue);
    // Idle motorcycle Doppler + a few metres of GPS wander must stay parked.
    expect(t.next(_north(lat, 6), lng, 11, t0 + 4000), 0);
    expect(t.isHeld, isTrue);
  });

  test('stillness does not hold while driving 40 km/h', () {
    final t = StillnessTracker();
    const lat = 24.8;
    const lng = 121.0;
    const t0 = 5000000;
    var last = t.next(lat, lng, 40, t0);
    for (var i = 1; i <= 10; i++) {
      last = t.next(_north(lat, 4.4 * i), lng, 40, t0 + i * 400);
    }
    expect(last, 40);
    expect(t.isHeld, isFalse);
  });

  test('stale last-known speed is ignored', () {
    final t = StillnessTracker();
    expect(t.next(24.8, 120.9, 72, 1, stale: true), 0);
    expect(t.isHeld, isTrue);
  });

  test('path speed wins over noisy Doppler', () {
    expect(stabilizeSpeed(54, accuracyM: 8, movedM: 12, dtSec: 1, pathKmh: 43), 43);
    expect(stabilizeSpeed(34, accuracyM: 8, movedM: 12, dtSec: 1, pathKmh: 43), 43);
  });

  test('Doppler kept on a GPS teleport', () {
    expect(stabilizeSpeed(45, accuracyM: 8, movedM: 80, dtSec: 0.5, pathKmh: 160), 45);
  });

  test('path speed wins over a 4 km/h Doppler drop', () {
    expect(stabilizeSpeed(4, accuracyM: 12, movedM: 2, dtSec: 0.4, pathKmh: 46), 46);
    expect(stabilizeSpeed(10, pathKmh: 52), 52);
    expect(stabilizeSpeed(57, pathKmh: 11), 57);
    expect(stabilizeSpeed(0, pathKmh: 46), 46);
    expect(stabilizeSpeed(8, accuracyM: 15, movedM: 1, dtSec: 0.4, pathKmh: 45), 45);
  });

  test('course heading and implied speed after 12 m north', () {
    final c = CourseTracker();
    const lat = 24.8;
    const lng = 121.0;
    expect(c.next(lat, lng, 0), isNull);
    expect(c.next(_north(lat, 5), lng, 400), isNull);
    final h = c.next(_north(lat, 12), lng, 1000);
    expect(h, isNotNull);
    expect(h!, lessThan(8));
    expect(c.impliedKmh, isNotNull);
    expect(c.impliedKmh!, greaterThan(38));
    expect(c.impliedKmh!, lessThan(50));
  });

  test('course ignores a 40 m GPS teleport', () {
    final c = CourseTracker();
    const lat = 24.8;
    const lng = 121.0;
    c.next(lat, lng, 0);
    final h = c.next(_north(lat, 12), lng, 1000);
    final implied = c.impliedKmh;
    expect(h, isNotNull);
    final after = c.next(_north(lat, 52), lng, 1300);
    expect(after, h);
    expect(c.impliedKmh, implied);
  });

  test('course ignores a one-window speed crash', () {
    final c = CourseTracker();
    const lat = 24.8;
    const lng = 121.0;
    c.next(lat, lng, 0);
    c.next(_north(lat, 12), lng, 1000);
    final held = c.impliedKmh!;
    c.next(_north(lat, 24), lng, 4500);
    expect(c.impliedKmh, held);
    c.next(_north(lat, 36), lng, 5500);
    expect((c.impliedKmh! - held).abs(), lessThan(8));
  });
  test('course waits for accuracy-sized travel before heading', () {
    final c = CourseTracker();
    const lat = 24.8;
    const lng = 121.0;
    c.next(lat, lng, 0, 25);
    expect(c.next(_north(lat, 12), lng, 1000, 25), isNull);
    expect(c.impliedKmh, isNull);
    expect(c.next(_north(lat, 28), lng, 2000, 25), isNotNull);
  });

  test('speed lock hides the first flashes then takes the median', () {
    final lock = SpeedLock();
    expect(lock.next(46, hasPath: false), 0);
    expect(lock.next(8, hasPath: false), 0);
    expect(lock.next(4, hasPath: false), 0);
    expect(lock.next(46, hasPath: false), 0);
    expect(lock.next(46, hasPath: false), 46);
    expect(lock.next(88, hasPath: true), 88);
    expect(lock.next(52, hasPath: false), 52);
  });

  test('speed smoother ignores a few km/h of wobble', () {
    final s = SpeedSmoother();
    s.next(50, 1);
    for (final raw in [53.0, 47.0, 52.0, 48.0, 54.0, 46.0]) {
      expect(s.next(raw, 1), 50);
    }
  });

  test('speed smoother damps a 34 to 54 jump', () {
    final s = SpeedSmoother();
    s.next(34, 0.4);
    final v = s.next(54, 0.4);
    expect(v, greaterThan(34));
    expect(v, lessThan(50));
  });

  test('smoother barely moves on one zero, then follows a real stop', () {
    final s = SpeedSmoother();
    s.next(50, 0.4);
    expect(s.next(0, 0.4), greaterThan(45));
    final second = s.next(0, 0.4);
    expect(second, lessThan(20));
  });

  test('no heading means no camera ahead', () {
    const cam = Camera(
      id: 'test',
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
    final result = evaluateAlert(
      fix: const GpsFix(
        lat: 24.80755,
        lng: 120.95785,
        speedKmh: 58,
        heading: null,
        accuracyM: 8,
        timestamp: 70000,
      ),
      nearby: [cam],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(result.view.camera, isNull);
  });

  test('雙向 alerts both ways; one-way opposite stays silent', () {
    const both = Camera(
      id: 'both',
      lat: 24.84,
      lng: 121.01,
      heading: null,
      bidir: true,
      direct: 'both',
      limitKph: 50,
      road: '測試路雙向',
      city: '新竹市',
      source: CameraSource.npa7320,
      updatedAt: '2026-08-31',
    );
    const northOnly = Camera(
      id: 'tai1-n',
      lat: 24.84,
      lng: 121.01,
      heading: 0,
      bidir: false,
      direct: 'N',
      limitKph: 60,
      road: '台1 竹北 北上',
      city: '新竹縣',
      source: CameraSource.npa7320,
      updatedAt: '2026-08-31',
    );
    final southbound = GpsFix(
      lat: 24.842,
      lng: 121.01,
      speedKmh: 48,
      heading: 180,
      accuracyM: 8,
      timestamp: 1,
    );
    final northbound = GpsFix(
      lat: 24.838,
      lng: 121.01,
      speedKmh: 48,
      heading: 0,
      accuracyM: 8,
      timestamp: 1,
    );
    final bothWay = evaluateAlert(
      fix: southbound,
      nearby: [both],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(bothWay.view.camera?.id, 'both');
    expect(bothWay.firedBecause, 'bidirectional');
    final silent = evaluateAlert(
      fix: southbound,
      nearby: [northOnly],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(silent.view.camera, isNull);
    expect(silent.firedBecause, isNull);
    final strip = evaluateAlert(
      fix: northbound,
      nearby: [northOnly],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(strip.view.camera?.id, 'tai1-n');
    expect(strip.firedBecause, 'match');
    expect(strip.fileDirect, 'N');
    final slow = evaluateAlert(
      fix: GpsFix(
        lat: 24.842,
        lng: 121.01,
        speedKmh: 8,
        heading: 180,
        accuracyM: 8,
        timestamp: 1,
      ),
      nearby: [northOnly],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(slow.view.camera?.id, 'tai1-n');
    expect(slow.firedBecause, 'low_speed_skip');
  });

  test('a camera still ahead is kept, and one you passed is dropped', () {
    const cam = Camera(
      id: 'pole',
      lat: 24.81,
      lng: 120.97,
      heading: 0,
      bidir: false,
      limitKph: 50,
      road: '測試路',
      city: '新竹市',
      source: CameraSource.npa7320,
      updatedAt: '2026-09-01',
    );
    final memory = AlertMemory();
    final approaching = evaluateAlert(
      fix: const GpsFix(
        lat: 24.8085,
        lng: 120.97,
        speedKmh: 36,
        heading: 0,
        accuracyM: 8,
        timestamp: 1,
      ),
      nearby: [cam],
      settings: const AppSettings(),
      memory: memory,
    );
    expect(approaching.view.camera?.id, 'pole');
    final passed = evaluateAlert(
      fix: const GpsFix(
        lat: 24.8104,
        lng: 120.97,
        speedKmh: 36,
        heading: 0,
        accuracyM: 8,
        timestamp: 2,
      ),
      nearby: [cam],
      settings: const AppSettings(),
      memory: memory,
    );
    expect(passed.view.camera, isNull);
    expect(memory.passed, contains('pole'));
  });

  test('a pole on the next block does not warn', () {
    const cam = Camera(
      id: 'side',
      lat: 24.80314,
      lng: 120.96158,
      heading: null,
      bidir: true,
      limitKph: 50,
      road: '旁邊路',
      city: '新竹市',
      source: CameraSource.npa7320,
      updatedAt: '2026-09-01',
    );
    final result = evaluateAlert(
      fix: const GpsFix(
        lat: 24.8,
        lng: 120.96,
        speedKmh: 45,
        heading: 0,
        accuracyM: 8,
        timestamp: 1,
      ),
      nearby: [cam],
      settings: const AppSettings(),
      memory: AlertMemory(),
    );
    expect(result.view.camera, isNull);
  });

  test('one close GPS jump does not cancel a camera you have not reached', () {
    const cam = Camera(
      id: 'jump',
      lat: 24.81,
      lng: 120.97,
      heading: 0,
      bidir: false,
      limitKph: 50,
      road: '測試路',
      city: '新竹市',
      source: CameraSource.npa7320,
      updatedAt: '2026-09-01',
    );
    final memory = AlertMemory();
    evaluateAlert(
      fix: const GpsFix(
        lat: 24.806,
        lng: 120.97,
        speedKmh: 40,
        heading: 0,
        accuracyM: 12,
        timestamp: 1,
      ),
      nearby: [cam],
      settings: const AppSettings(),
      memory: memory,
    );
    final jumped = evaluateAlert(
      fix: const GpsFix(
        lat: 24.80985,
        lng: 120.97,
        speedKmh: 40,
        heading: 0,
        accuracyM: 12,
        timestamp: 2,
      ),
      nearby: [cam],
      settings: const AppSettings(),
      memory: memory,
    );
    expect(jumped.view.camera, isNull);
    expect(memory.passed, isNot(contains('jump')));
    final stillAhead = evaluateAlert(
      fix: const GpsFix(
        lat: 24.807,
        lng: 120.97,
        speedKmh: 40,
        heading: 0,
        accuracyM: 12,
        timestamp: 3,
      ),
      nearby: [cam],
      settings: const AppSettings(),
      memory: memory,
    );
    expect(stillAhead.view.camera?.id, 'jump');
  });
}
