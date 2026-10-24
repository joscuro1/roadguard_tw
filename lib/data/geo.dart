import 'dart:math' as math;

const _earthM = 6371000.0;
const stationaryKmh = 5.0;
const stillHoldMs = 2200;
const stillDisplaceM = 12.0;
const stillResumeM = 14.0;
const stillResumeKmh = 12.0;
const stillReanchorM = 30.0;
const gpsStallMs = 8000;
const courseMinM = 10.0;
const gpsJumpKmh = 150.0;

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
/// A 10 m path speed beats a single bad Doppler sample (4 km/h while riding 46).
double stabilizeSpeed(
  double speedKmh, {
  double? accuracyM,
  double? movedM,
  double? dtSec,
  double? pathKmh,
}) {
  if (speedKmh.isNaN || speedKmh < 0) speedKmh = 0;
  if (pathKmh != null && pathKmh >= 12 && pathKmh <= 180) {
    if (speedKmh >= 12 && speedKmh <= 140 && pathKmh > 140) return speedKmh;
    if (speedKmh >= 12 && pathKmh <= 140) {
      final hi = math.max(speedKmh, pathKmh);
      final lo = math.min(speedKmh, pathKmh);
      // 57 → 10 while still rolling is a bad fix, not braking. Keep the higher one.
      if (hi - lo > 18 && lo < hi * 0.55) return hi;
    }
    if (pathKmh <= 140) return pathKmh;
    return speedKmh >= 12 ? speedKmh : pathKmh;
  }
  if (speedKmh <= 0) return 0;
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
  if (movedM != null && dtSec != null && dtSec > 0.25 && dtSec < 3) {
    final implied = (movedM / dtSec) * 3.6;
    if (implied < stationaryKmh && speedKmh < 20) return 0;
    if (implied < 8 && speedKmh < 16 && implied < speedKmh * 0.45) return 0;
  }
  return speedKmh;
}

/// The painted number never leaps. Noise under 4 km/h is ignored. A real
/// change ticks one km/h per GPS fix. One false 0 is ignored. A stop that
/// keeps coming drops the target to 0; the dial counts down.
class SpeedSmoother {
  double _shown = 0;
  int _crash = 0;
  int _dir = 0;
  int _agree = 0;

  void reset() {
    _shown = 0;
    _crash = 0;
    _dir = 0;
    _agree = 0;
  }

  double next(double rawKmh, double _dtSec) {
    if (rawKmh.isNaN || rawKmh < 0) rawKmh = 0;
    if (_shown <= 0) {
      _shown = rawKmh >= 8 ? rawKmh.roundToDouble() : 0;
      _crash = 0;
      _dir = 0;
      _agree = 0;
      return _shown;
    }
    if (rawKmh < 1 && _shown < 12) {
      _shown = 0;
      _agree = 0;
      return 0;
    }

    final crash = _shown >= 15 && rawKmh <= _shown * 0.45 && (_shown - rawKmh) > 18;
    _crash = crash ? _crash + 1 : 0;
    if (crash && _crash == 1) {
      _agree = 0;
      return _shown;
    }
    if (crash) {
      _shown = 0;
      _agree = 0;
      return 0;
    }

    final delta = rawKmh - _shown;
    if (delta.abs() < 4) {
      _agree = 0;
      _dir = 0;
      return _shown;
    }
    final dir = delta > 0 ? 1 : -1;
    if (_dir == dir) {
      _agree += 1;
    } else {
      _dir = dir;
      _agree = 1;
    }
    // Two fixes in a row, then one km/h. dt is unused for the size of the step
    // so a 400 ms GPS fix cannot skip 47 → 58.
    if (_agree >= 2) _shown += dir;
    return _shown;
  }
}

/// Heading + path speed from 10 m of travel. GPS bearing is often 0/empty without network assist.
class CourseTracker {
  double? _lat;
  double? _lng;
  int? _t;
  double? heading;
  double? impliedKmh;
  double? _pendingKmh;

  void reset() {
    _lat = null;
    _lng = null;
    _t = null;
    heading = null;
    impliedKmh = null;
    _pendingKmh = null;
  }

  /// Drop a stale cruise pace after the bike has actually stopped.
  void forgetPace() {
    impliedKmh = null;
    _pendingKmh = null;
  }

  void _acceptImplied(double v) {
    if (v > 180) return;
    final prev = impliedKmh;
    if (prev != null && (v - prev).abs() > 22) {
      if (_pendingKmh != null && (v - _pendingKmh!).abs() <= 12) {
        impliedKmh = v;
        _pendingKmh = null;
      } else {
        _pendingKmh = v;
      }
      return;
    }
    impliedKmh = v;
    _pendingKmh = null;
  }

  double? next(double lat, double lng, [int? ts, double? accuracyM]) {
    if (_lat == null || _lng == null) {
      _lat = lat;
      _lng = lng;
      _t = ts;
      return heading;
    }
    final d = haversineM(_lat!, _lng!, lat, lng);
    final dt = (_t != null && ts != null) ? (ts - _t!) / 1000.0 : null;
    final need = accuracyM != null && accuracyM > courseMinM ? accuracyM : courseMinM;
    if (dt != null && dt >= 4) {
      final v = d >= need ? (d / dt) * 3.6 : 0.0;
      if (v <= 160) _acceptImplied(v);
      _lat = lat;
      _lng = lng;
      _t = ts;
      return heading;
    }
    if (d >= need) {
      if (dt != null && dt >= 0.2) {
        final v = (d / dt) * 3.6;
        if (v > 160) {
          _lat = lat;
          _lng = lng;
          if (ts != null) _t = ts;
          return heading;
        }
        if (v <= 180) _acceptImplied(v);
      }
      heading = bearingDeg(_lat!, _lng!, lat, lng);
      _lat = lat;
      _lng = lng;
      if (ts != null) _t = ts;
    }
    return heading;
  }
}

/// Hide the gauge until 5 GPS samples agree, so open-app Doppler does not flash 4 / 46 / 8.
class SpeedLock {
  final List<double> _q = [];
  bool _live = false;

  void reset() {
    _q.clear();
    _live = false;
  }

  double next(double speedKmh, {required bool hasPath}) {
    if (hasPath) _live = true;
    if (_live) {
      _q.clear();
      return speedKmh;
    }
    _q.add(speedKmh);
    while (_q.length > 5) {
      _q.removeAt(0);
    }
    if (_q.length < 5) return 0;
    final s = [..._q]..sort();
    _live = true;
    return s[2];
  }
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
