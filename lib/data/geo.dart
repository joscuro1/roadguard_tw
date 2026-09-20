import 'dart:math' as math;

const _earthM = 6371000.0;
const stationaryKmh = 5.0;
const stillHoldMs = 2200;
const stillDisplaceM = 12.0;
const stillResumeM = 14.0;
const stillResumeKmh = 12.0;
const stillReanchorM = 30.0;
const gpsStallMs = 3000;

double haversineM(double lat1, double lng1, double lat2, double lng2) {
  final p1 = lat1 * math.pi / 180;
  final p2 = lat2 * math.pi / 180;
  final dPhi = (lat2 - lat1) * math.pi / 180;
  final dL = (lng2 - lng1) * math.pi / 180;
  final a = math.sin(dPhi / 2) * math.sin(dPhi / 2) +
      math.cos(p1) * math.cos(p2) * math.sin(dL / 2) * math.sin(dL / 2);
  return 2 * _earthM * math.asin(math.min(1, math.sqrt(a)));
}

/// Compass bearing from A to B, 0 = north, clockwise.
double bearingDeg(double lat1, double lng1, double lat2, double lng2) {
  final p1 = lat1 * math.pi / 180;
  final p2 = lat2 * math.pi / 180;
  final dL = (lng2 - lng1) * math.pi / 180;
  final y = math.sin(dL) * math.cos(p2);
  final x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dL);
  final deg = math.atan2(y, x) * 180 / math.pi;
  return (deg + 360) % 360;
}

double smallestAngle(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

double lerp(double a, double b, double t) => a + (b - a) * t;

/// Drop GPS jitter so a phone on a nightstand does not read 1–4 km/h.
double stabilizeSpeed(
  double speedKmh, {
  double? accuracyM,
  double? movedM,
  double? dtSec,
}) {
  if (speedKmh.isNaN || speedKmh <= 0) return 0;
  if (speedKmh < stationaryKmh) return 0;
  // Overlay / background GPS often has Doppler only — no displacement.
  // Idle motorcycle vibration reads 6–15 km/h while the bike is parked.
  if (movedM == null && speedKmh < 12) return 0;
  if (movedM != null &&
      accuracyM != null &&
      movedM < (accuracyM * 0.5 < 2 ? 2 : accuracyM * 0.5) &&
      speedKmh < 12) {
    return 0;
  }
  if (movedM != null && dtSec != null && dtSec > 0.25) {
    final implied = (movedM / dtSec) * 3.6;
    if (implied < stationaryKmh && speedKmh < 20) return 0;
    if (implied < 8 && speedKmh < 16 && implied < speedKmh * 0.45) return 0;
  }
  return speedKmh;
}

/// Forces speed to 0 after a few seconds of no real displacement (traffic light).
class StillnessTracker {
  final List<_Sample> _samples = [];
  bool _held = false;
  double? _holdLat;
  double? _holdLng;

  bool get isHeld => _held;

  void reset() {
    _samples.clear();
    _held = false;
    _holdLat = null;
    _holdLng = null;
  }

  void holdAt(double lat, double lng, int timestamp) {
    _held = true;
    _holdLat = lat;
    _holdLng = lng;
    _samples
      ..clear()
      ..add(_Sample(lat, lng, timestamp));
  }

  double next(double lat, double lng, double speedKmh, int timestamp, {bool stale = false}) {
    if (stale) {
      holdAt(lat, lng, timestamp);
      return 0;
    }

    _samples.add(_Sample(lat, lng, timestamp));
    final cutoff = timestamp - stillHoldMs - 500;
    while (_samples.length > 1 && _samples.first.t < cutoff) {
      _samples.removeAt(0);
    }

    if (_held) {
      final d = _holdLat != null && _holdLng != null ? haversineM(_holdLat!, _holdLng!, lat, lng) : 0.0;
      if (d >= stillResumeM && speedKmh >= stillResumeKmh) {
        _held = false;
        _holdLat = null;
        _holdLng = null;
        _samples
          ..clear()
          ..add(_Sample(lat, lng, timestamp));
        return speedKmh;
      }
      if (d > stillReanchorM) {
        _holdLat = lat;
        _holdLng = lng;
      }
      return 0;
    }

    if (_samples.length <= 2 && speedKmh < stillResumeKmh) {
      holdAt(lat, lng, timestamp);
      return 0;
    }

    final oldest = _samples.first;
    final span = timestamp - oldest.t;
    final net = haversineM(oldest.lat, oldest.lng, lat, lng);
    if (span >= stillHoldMs && net < stillDisplaceM) {
      holdAt(lat, lng, timestamp);
      return 0;
    }
    return speedKmh;
  }
}

class _Sample {
  const _Sample(this.lat, this.lng, this.t);
  final double lat;
  final double lng;
  final int t;
}
