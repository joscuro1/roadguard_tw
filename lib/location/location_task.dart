import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

import '../data/geo.dart';

/// GPS isolate for the location-type foreground service.
/// Forwards fixes to the UI isolate. Alert voice + gauge stay on the main isolate.
class LocationTaskHandler extends TaskHandler {
  StreamSubscription<Position>? _sub;
  Position? _last;
  final StillnessTracker _still = StillnessTracker();

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final settings = LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen((pos) {
      _last = pos;
      _emit(pos);
    });
  }

  void _emit(Position pos, {bool stale = false}) {
    FlutterForegroundTask.sendDataToMain({
      'lat': pos.latitude,
      'lng': pos.longitude,
      'speed': stale ? 0 : pos.speed,
      'heading': pos.heading,
      'accuracy': pos.accuracy,
      'ts': pos.timestamp.millisecondsSinceEpoch,
      'stale': stale,
    });
    final raw = stale || pos.speed.isNaN || pos.speed < 0 ? 0.0 : pos.speed * 3.6;
    _still.next(
      pos.latitude,
      pos.longitude,
      stabilizeSpeed(raw, accuracyM: pos.accuracy),
      pos.timestamp.millisecondsSinceEpoch,
      stale: stale,
    );
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    final pos = _last;
    if (pos == null) return;
    final age = timestamp.difference(pos.timestamp).inMilliseconds;
    if (age >= gpsStallMs) {
      _still.holdAt(pos.latitude, pos.longitude, timestamp.millisecondsSinceEpoch);
      _emit(pos, stale: true);
    }
    // Do not re-broadcast the last Doppler speed — that makes an idling
    // motorcycle look like it is rolling while the overlay is on.
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _sub?.cancel();
    _sub = null;
    _still.reset();
  }

  @override
  void onReceiveData(Object data) {}

  @override
  void onNotificationButtonPressed(String id) {}

  @override
  void onNotificationPressed() {
    FlutterForegroundTask.launchApp('/');
  }

  @override
  void onNotificationDismissed() {}
}
