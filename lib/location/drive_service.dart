import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../alert/alert_engine.dart';
import '../alert/voice_alerts.dart';
import '../data/camera_repository.dart';
import '../data/geo.dart';
import '../data/pass_log.dart';
import '../data/road_limit.dart';
import '../data/road_limit_repository.dart';
import '../data/trip_log.dart';
import '../models/camera.dart';
import '../settings/app_settings.dart';
import 'drive_state.dart';
import 'overlay_bridge.dart';

class DriveService {
  DriveService({
    required this.state,
    required this.repository,
    required this.settings,
    required this.startCallback,
  }) {
    OverlayBridge.bind(onDismissed: _onOverlayDismissed);
  }

  final DriveState state;
  final CameraRepository repository;
  final SettingsStore settings;
  final void Function() startCallback;
  final VoiceAlerts voice = VoiceAlerts();
  final PassLog passes = PassLog();
  final TripLog trips = TripLog();
  final String rideId = DateTime.now().millisecondsSinceEpoch.toString();

  bool running = false;
  bool _startInFlight = false;
  StreamSubscription<Position>? _gpsSub;
  final RoadLimitRepository roads = RoadLimitRepository();
  final RoadLimitMemory _roadMemory = RoadLimitMemory();
  AlertMemory _memory = AlertMemory();
  Position? _lastPos;
  double? _lastLat;
  double? _lastLng;
  int _lastFixTs = 0;
  double? _lastMovingHeading;
  int _lastSpokenAt = 0;
  DateTime _lastApplied = DateTime.now();
  Timer? _stallTimer;
  final StillnessTracker _still = StillnessTracker();
  final SpeedSmoother _smooth = SpeedSmoother();
  final CourseTracker _course = CourseTracker();
  final SpeedLock _lock = SpeedLock();
  int _overlayShown = 0;
  int _jumpRejects = 0;
  double _idleFor = 0;

  Future<void> start() async {
    if (_startInFlight) return;
    if (running && state.phase == DrivePhase.live) return;
    _startInFlight = true;
    try {
      await _startBody();
    } finally {
      _startInFlight = false;
    }
  }

  Future<void> _startBody() async {
    // Paint the speedometer before any file or voice work. A stuck load must
    // not leave the power button dead on "Loading cameras".
    state.setPhase(DrivePhase.starting, error: 'Getting location…');
    try {
      await repository.ensureLoaded();
    } catch (_) {}
    state.setCameraCount(repository.size);
    unawaited(roads.ensureLoaded());
    unawaited(voice.warm());
    try {
      await settings.hydrate();
      await passes.load();
      await trips.load();
    } catch (_) {}
    if (state.phase != DrivePhase.live) {
      state.setPhase(DrivePhase.starting, error: 'Getting location…');
    }

    final ok = await _ensurePermissions();
    if (!ok) {
      running = false;
      if (state.error == null || state.error == 'Getting location…') {
        state.setPhase(DrivePhase.starting, error: 'Tap to enable location');
      }
      return;
    }

    running = true;
    _memory = AlertMemory();
    _roadMemory.reset();
    _lastPos = null;
    _lastLat = null;
    _lastLng = null;
    _lastFixTs = 0;
    _lastMovingHeading = null;
    _overlayShown = 0;
    _jumpRejects = 0;
    _lastApplied = DateTime.now();
    _still.reset();
    _smooth.reset();
    _course.reset();
    _lock.reset();
    await _startForeground();
    await _startGps();
    _armStallWatch();
  }

  Future<bool> _ensurePermissions() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      state.setPhase(DrivePhase.starting, error: 'Tap to turn on Location');
      await Geolocator.openLocationSettings();
      return false;
    }

    var loc = await Geolocator.checkPermission();
    if (loc == LocationPermission.denied) {
      loc = await Geolocator.requestPermission();
    }
    if (loc == LocationPermission.denied) {
      await Permission.locationWhenInUse.request();
      loc = await Geolocator.checkPermission();
    }
    if (loc == LocationPermission.deniedForever) {
      state.setPhase(DrivePhase.starting, error: 'Tap to enable location');
      await openAppSettings();
      return false;
    }
    if (loc == LocationPermission.denied) {
      state.setPhase(DrivePhase.starting, error: 'Tap to enable location');
      return false;
    }

    if (Platform.isAndroid) {
      final n = await FlutterForegroundTask.checkNotificationPermission();
      if (n != NotificationPermission.granted) {
        await FlutterForegroundTask.requestNotificationPermission();
      }
    }
    return true;
  }

  void _initForeground() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'roadguard_quiet',
        channelName: 'RoadguardTW drive',
        channelDescription: 'Quiet status while detecting cameras. Not an alert.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(1000),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
  }

  Future<void> _startForeground() async {
    if (!Platform.isAndroid) return;
    _initForeground();
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.restartService();
      return;
    }
    await FlutterForegroundTask.startService(
      serviceId: 256,
      notificationTitle: 'RoadguardTW',
      notificationText: 'Detecting cameras',
      notificationInitialRoute: '/',
      callback: startCallback,
      serviceTypes: [ForegroundServiceTypes.location],
    );
  }

  Future<void> _startGps() async {
    await _stopGps();
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && running) _onPosition(last, stale: true);
    } catch (_) {}

    final settings = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
      intervalDuration: Duration(milliseconds: 400),
      forceLocationManager: false,
    );
    _gpsSub = Geolocator.getPositionStream(locationSettings: settings).listen(
      _onPosition,
      onError: (_) {
        if (running && state.phase != DrivePhase.live) {
          state.setPhase(DrivePhase.starting, error: 'Getting location…');
        }
      },
    );
  }

  void _onPosition(Position pos, {bool stale = false}) {
    if (!running) return;

    if (stale) {
      if (state.phase != DrivePhase.live) state.setPhase(DrivePhase.live, clearError: true);
      applyFix(GpsFix(
        lat: pos.latitude,
        lng: pos.longitude,
        speedKmh: 0,
        heading: null,
        accuracyM: pos.accuracy,
        timestamp: pos.timestamp.millisecondsSinceEpoch,
      ));
      return;
    }

    var rawKmh = 0.0;
    if (!pos.speed.isNaN && pos.speed >= 0) {
      rawKmh = pos.speed * 3.6;
    }

    if (_lastPos != null) {
      final dtSec = pos.timestamp.difference(_lastPos!.timestamp).inMilliseconds / 1000.0;
      final d = haversineM(_lastPos!.latitude, _lastPos!.longitude, pos.latitude, pos.longitude);
      if ((pos.speed.isNaN || pos.speed < 0) && dtSec > 0.4) {
        rawKmh = (d / dtSec) * 3.6;
      }
    }

    final refined = _refine(
      lat: pos.latitude,
      lng: pos.longitude,
      rawKmh: rawKmh,
      ts: pos.timestamp.millisecondsSinceEpoch,
      accuracyM: pos.accuracy,
      stale: stale,
    );
    if (refined.skip) return;

    _lastPos = pos;
    _lastLat = pos.latitude;
    _lastLng = pos.longitude;
    _lastFixTs = pos.timestamp.millisecondsSinceEpoch;
    _lastApplied = DateTime.now();
    if (state.phase != DrivePhase.live) state.setPhase(DrivePhase.live, clearError: true);

    applyFix(GpsFix(
      lat: pos.latitude,
      lng: pos.longitude,
      speedKmh: refined.speedKmh,
      heading: refined.heading,
      accuracyM: pos.accuracy,
      timestamp: pos.timestamp.millisecondsSinceEpoch,
    ));
  }

  ({double speedKmh, double? heading, bool skip}) _refine({
    required double lat,
    required double lng,
    required double rawKmh,
    required int ts,
    double? accuracyM,
    bool stale = false,
  }) {
    double? movedM;
    double? dtSec;
    if (_lastLat != null && _lastLng != null) {
      movedM = haversineM(_lastLat!, _lastLng!, lat, lng);
      if (_lastFixTs > 0 && ts > _lastFixTs) {
        dtSec = (ts - _lastFixTs) / 1000.0;
      }
    }

    if (movedM != null && dtSec != null && dtSec >= 0.2 && dtSec < 4 && (movedM / dtSec) * 3.6 > gpsJumpKmh) {
      _jumpRejects++;
      if (_jumpRejects < 3) {
        return (speedKmh: 0, heading: _lastMovingHeading, skip: true);
      }
    } else {
      _jumpRejects = 0;
    }

    _course.next(lat, lng, ts, accuracyM);

    final stepDt = dtSec == null ? 0.4 : (dtSec > 1.2 ? 1.2 : dtSec);
    final stepPace = (movedM != null && dtSec != null && dtSec >= 0.2) ? (movedM / dtSec) * 3.6 : rawKmh;
    if (rawKmh < 8 && stepPace < 8) {
      _idleFor += stepDt;
    } else {
      _idleFor = 0;
    }
    if (_idleFor >= 0.7) _course.forgetPace();

    var speedKmh = stabilizeSpeed(
      rawKmh,
      accuracyM: accuracyM,
      movedM: movedM,
      dtSec: dtSec,
      pathKmh: _course.impliedKmh,
    );
    final cruising = speedKmh >= 20 || (_course.impliedKmh ?? 0) >= 20;
    if (cruising) {
      if (_still.isHeld) _still.reset();
    } else {
      speedKmh = _still.next(lat, lng, speedKmh, ts, stale: stale);
    }
    speedKmh = _lock.next(speedKmh, hasPath: (_course.impliedKmh ?? 0) >= 12);
    speedKmh = _smooth.next(speedKmh, dtSec ?? 0.4);
    double? heading;
    if (speedKmh < 1) {
      heading = _lastMovingHeading;
    } else {
      heading = _course.heading ?? _lastMovingHeading;
      if (heading != null) _lastMovingHeading = heading;
    }
    return (speedKmh: speedKmh, heading: heading, skip: false);
  }

  void applyFix(GpsFix fix) {
    final nearby = repository.nearby(fix.lat, fix.lng, settings.value.alertDistanceM + 40);
    final result = evaluateAlert(
      fix: fix,
      nearby: nearby,
      settings: settings.value,
      memory: _memory,
    );
    final view = result.view;
    final roadLimit = roads.index?.update(
      _roadMemory,
      lat: fix.lat,
      lng: fix.lng,
      heading: fix.heading,
      speedKmh: fix.speedKmh,
    );
    state.applyFix(
      speedKmh: view.speedKmh,
      gpsBars: view.gpsBars,
      limitKph: view.limitKph,
      roadLimitKmh: roadLimit,
      distanceM: view.distanceM,
      camera: view.camera,
      lowConfidence: view.lowConfidence,
      overLimit: view.overLimit,
      pulseOver: view.pulseOver,
      timestamp: fix.timestamp,
      lat: fix.lat,
      lng: fix.lng,
    );
    trips.noteMove(
      rideId: rideId,
      atMs: fix.timestamp,
      lat: fix.lat,
      lng: fix.lng,
      speedKmh: view.speedKmh,
    );

    if (result.voice != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastSpokenAt > 1500) {
        _lastSpokenAt = now;
        voice.speak(result.voice!.text, settings.value.voiceVolume);
        final cam = view.camera;
        if (cam != null) {
          final calls = result.voice!.kind == 'reminder' ? 2 : 1;
          unawaited(passes.note(
            rideId: trips.openRideId ?? rideId,
            cameraId: cam.id,
            name: (cam.road == null || cam.road!.isEmpty) ? 'Camera' : cam.road!,
            typeLabel: passTypeLabel(cam),
            limitKph: cam.limitKph,
            aheadM: view.distanceM ?? 0,
            calls: calls,
            atMs: now,
            fileDirect: result.fileDirect ?? '',
            gpsHeading: result.gpsHeading,
            firedBecause: result.firedBecause ?? '',
            note: cam.passNote,
          ));
        }
      }
    }

    _syncWakeLock(view.speedKmh);
    _syncOverlay(view);
  }

  void _armStallWatch() {
    _stallTimer ??= Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (!running) return;
      trips.tick(DateTime.now().millisecondsSinceEpoch);
      if (state.speedKmh <= 0) return;
      if (DateTime.now().difference(_lastApplied).inMilliseconds < gpsStallMs) return;
      final pos = _lastPos;
      if (pos == null) return;
      _still.holdAt(pos.latitude, pos.longitude, DateTime.now().millisecondsSinceEpoch);
      applyFix(GpsFix(
        lat: pos.latitude,
        lng: pos.longitude,
        speedKmh: 0,
        heading: _lastMovingHeading,
        accuracyM: pos.accuracy,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ));
    });
  }

  Future<void> _stopGps() async {
    await _gpsSub?.cancel();
    _gpsSub = null;
  }

  Future<void> _syncWakeLock(int speedKmh) async {
    final want = settings.value.keepScreenOn && running && speedKmh > 10;
    try {
      if (want) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {}
  }

  void _syncOverlay(AlertViewState view) {
    if (!Platform.isAndroid) return;
    if (!settings.value.floatingDisplay) return;
    OverlayBridge.update(
      speed: _overlaySpeed(view.speedKmh),
      limit: view.limitKph,
      dist: view.distanceM,
      over: view.overLimit,
    );
  }

  /// Keep the HUD at 0 until the bike is clearly rolling. Idle GPS Doppler
  /// otherwise flickers 4–14 km/h in the overlay.
  int _overlaySpeed(int speed) {
    if (speed <= 2) {
      _overlayShown = 0;
      return 0;
    }
    if (_overlayShown == 0 && speed < 10) return 0;
    _overlayShown = speed;
    return speed;
  }

  Future<void> applyOverlaySetting(bool on) async {
    if (!Platform.isAndroid) {
      await settings.setFloatingDisplay(on);
      return;
    }
    if (on) {
      await settings.setFloatingDisplay(true);
      await settings.setBackgroundMode(true);
      await OverlayBridge.setFloating(true);
      await OverlayBridge.enable();
      _syncOverlay(AlertViewState(
        speedKmh: state.speedKmh,
        gpsBars: state.gpsBars,
        limitKph: state.limitKph,
        distanceM: state.distanceM,
        camera: state.camera,
        lowConfidence: state.lowConfidence,
        overLimit: state.overLimit,
        overBy: 0,
        pulseOver: false,
      ));
    } else {
      await settings.setFloatingDisplay(false);
      await OverlayBridge.disable();
    }
  }

  void _onOverlayDismissed() {
    if (!settings.value.floatingDisplay) return;
    settings.setFloatingDisplay(false);
  }

  Future<void> shutdown() async {
    running = false;
    _stallTimer?.cancel();
    _stallTimer = null;
    // Do not wait on GPS, voice, or the foreground service. Those awaits
    // were what left the power button looking dead.
    unawaited(_stopGps());
    unawaited(voice.silence());
    unawaited(trips.flush());
    unawaited(settings.setFloatingDisplay(false));
    try {
      await OverlayBridge.forceClose().timeout(const Duration(milliseconds: 1200));
    } catch (_) {}
    exit(0);
  }

  Future<void> onLifecycle(AppLifecycleState lifecycle) async {
    if (lifecycle == AppLifecycleState.resumed) {
      if (running && _gpsSub == null) {
        await _startGps();
        _armStallWatch();
      }
      return;
    }
    if (lifecycle == AppLifecycleState.inactive || lifecycle == AppLifecycleState.paused) {
      if (settings.value.floatingDisplay) {
        await OverlayBridge.setFloating(true);
        if (!await OverlayBridge.canDraw()) {
          await OverlayBridge.enterPip();
        }
      }
      if (!settings.value.backgroundMode && !settings.value.floatingDisplay && running) {
        await _stopGps();
        _stallTimer?.cancel();
        _stallTimer = null;
        await _syncWakeLock(0);
      }
    }
  }

  Future<void> stop() async {
    running = false;
    _stallTimer?.cancel();
    _stallTimer = null;
    _still.reset();
    _smooth.reset();
    _course.reset();
    _lock.reset();
    _overlayShown = 0;
    _jumpRejects = 0;
    await _stopGps();
    await voice.silence();
    await _syncWakeLock(0);
    if (Platform.isAndroid) {
      await OverlayBridge.disable();
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    }
  }

  void onTaskData(Object data) {
    if (data is! Map) return;
    final lat = (data['lat'] as num?)?.toDouble();
    final lng = (data['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;
    final stale = data['stale'] == true;
    final ts = (data['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
    if (stale) {
      if (state.phase != DrivePhase.live) state.setPhase(DrivePhase.live, clearError: true);
      applyFix(GpsFix(
        lat: lat,
        lng: lng,
        speedKmh: 0,
        heading: null,
        accuracyM: (data['accuracy'] as num?)?.toDouble(),
        timestamp: ts,
      ));
      return;
    }
    // Flutter GPS is still live in the UI isolate — ignore the duplicate
    // overlay-service fix so Doppler noise is not applied twice.
    if (!stale && DateTime.now().difference(_lastApplied).inMilliseconds < 280) {
      return;
    }
    if (!stale && _lastFixTs > 0 && ts + 200 < _lastFixTs) return;

    final speedMps = (data['speed'] as num?)?.toDouble() ?? 0;
    final acc = (data['accuracy'] as num?)?.toDouble();
    if (state.phase != DrivePhase.live) state.setPhase(DrivePhase.live, clearError: true);

    var rawKmh = stale || speedMps.isNaN || speedMps < 0 ? 0.0 : speedMps * 3.6;
    if (!stale && (speedMps.isNaN || speedMps < 0) && _lastLat != null && _lastLng != null && _lastFixTs > 0 && ts > _lastFixTs) {
      final dt = (ts - _lastFixTs) / 1000.0;
      if (dt > 0.4) {
        rawKmh = (haversineM(_lastLat!, _lastLng!, lat, lng) / dt) * 3.6;
      }
    }
    final refined = _refine(
      lat: lat,
      lng: lng,
      rawKmh: rawKmh,
      ts: ts,
      accuracyM: acc,
      stale: stale,
    );
    if (refined.skip) return;
    _lastLat = lat;
    _lastLng = lng;
    _lastFixTs = ts;
    _lastApplied = DateTime.now();
    applyFix(GpsFix(
      lat: lat,
      lng: lng,
      speedKmh: refined.speedKmh,
      heading: refined.heading,
      accuracyM: acc,
      timestamp: ts,
    ));
  }
}
