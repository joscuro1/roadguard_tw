import 'dart:convert';
import 'dart:math' as math;

import 'geo.dart';

/// Quiet 省道 limit from data.gov.tw 105021. Not the camera gauge limit.
class RoadSign {
  const RoadSign({
    required this.id,
    required this.sourceDataset,
    required this.sourceRow,
    required this.route,
    required this.kMarker,
    required this.k,
    required this.lat,
    required this.lng,
    required this.limitKmh,
    required this.directionRaw,
    required this.headingDeg,
    required this.bidir,
    required this.surveyDate,
    required this.status,
  });

  final String id;
  final String sourceDataset;
  final int sourceRow;
  final String route;
  final String kMarker;
  final double k;
  final double lat;
  final double lng;
  final int limitKmh;
  final String directionRaw;
  final double? headingDeg;
  final bool bidir;
  final String surveyDate;
  final String status;

  factory RoadSign.fromJson(Map<String, dynamic> json) {
    return RoadSign(
      id: json['id'] as String,
      sourceDataset: json['source_dataset'] as String? ?? '105021',
      sourceRow: (json['source_row'] as num).toInt(),
      route: json['route'] as String,
      kMarker: json['k_marker'] as String,
      k: (json['k'] as num).toDouble(),
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      limitKmh: (json['limit_kmh'] as num).toInt(),
      directionRaw: json['direction_raw'] as String? ?? '',
      headingDeg: (json['heading_deg'] as num?)?.toDouble(),
      bidir: json['bidir'] == true,
      surveyDate: json['survey_date'] as String? ?? '',
      status: json['status'] as String? ?? '',
    );
  }
}

/// Compact runtime table. One sign per line, tab-separated.
/// Built so the phone does not json-decode a multi-megabyte file on the UI thread.
@pragma('vm:entry-point')
List<RoadSign> parseRoadLimitText(String raw) {
  final out = <RoadSign>[];
  for (final line in const LineSplitter().convert(raw)) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final p = line.split('\t');
    if (p.length < 12) continue;
    final row = int.tryParse(p[0]);
    final k = double.tryParse(p[3]);
    final lat = double.tryParse(p[4]);
    final lng = double.tryParse(p[5]);
    final limit = int.tryParse(p[6]);
    if (row == null || k == null || lat == null || lng == null || limit == null) continue;
    out.add(RoadSign(
      id: '105021-$row',
      sourceDataset: '105021',
      sourceRow: row,
      route: p[1],
      kMarker: p[2],
      k: k,
      lat: lat,
      lng: lng,
      limitKmh: limit,
      directionRaw: p[7],
      headingDeg: p[8].isEmpty ? null : double.tryParse(p[8]),
      bidir: p[9] == '1',
      surveyDate: p[10],
      status: p[11],
    ));
  }
  return out;
}

class RoadLimitMemory {
  int? limitKmh;
  String? route;
  String? signId;
  double? prevLat;
  double? prevLng;
  double? prevHeading;
  double prevSpeed = 0;

  void reset() {
    limitKmh = null;
    route = null;
    signId = null;
    prevLat = null;
    prevLng = null;
    prevHeading = null;
    prevSpeed = 0;
  }
}

const roadLeaveM = 120.0;
const roadMinKmh = 12.0;
const _passCrossM = 40.0;
const _passAheadM = 4.0;
const _passNowM = 12.0;
const _passMaxSegM = 160.0;

double coneFor(double heading) {
  const diagonals = [45.0, 135.0, 225.0, 315.0];
  for (final deg in diagonals) {
    if (smallestAngle(heading, deg) <= 1) return 45;
  }
  return 60;
}

class RoadLimitIndex {
  RoadLimitIndex(List<RoadSign> signs) {
    for (final sign in signs) {
      byRoute.putIfAbsent(sign.route, () => []).add(sign);
      final key = '${(sign.lat * 100).truncate()}:${(sign.lng * 100).truncate()}';
      _grid.putIfAbsent(key, () => []).add(sign);
    }
    for (final group in byRoute.values) {
      group.sort((a, b) => a.k.compareTo(b.k));
    }
  }

  final Map<String, List<RoadSign>> byRoute = {};
  final Map<String, List<RoadSign>> _grid = {};

  List<RoadSign> _nearby(double lat, double lng) {
    final cx = (lat * 100).truncate();
    final cy = (lng * 100).truncate();
    final out = <RoadSign>[];
    for (var dx = -1; dx <= 1; dx++) {
      for (var dy = -1; dy <= 1; dy++) {
        final cell = _grid['${cx + dx}:${cy + dy}'];
        if (cell != null) out.addAll(cell);
      }
    }
    return out;
  }

  double onRoute(String route, double lat, double lng) {
    final pts = byRoute[route];
    if (pts == null || pts.isEmpty) return 1e12;
    if (pts.length == 1) return haversineM(lat, lng, pts.first.lat, pts.first.lng);
    var best = 1e12;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      if ((a.lat - lat).abs() * 110540 > best + 80 && (b.lat - lat).abs() * 110540 > best + 80) {
        continue;
      }
      final d = _distPointSeg(lat, lng, a.lat, a.lng, b.lat, b.lng);
      if (d < best) {
        best = d;
        if (best <= roadLeaveM) return best;
      }
    }
    return best;
  }

  /// Last matching sign passed in the rider's direction. Blank after leaving that 省道.
  int? update(
    RoadLimitMemory mem, {
    required double lat,
    required double lng,
    required double? heading,
    required double speedKmh,
  }) {
    final route = mem.route;
    if (route != null && onRoute(route, lat, lng) > roadLeaveM) {
      mem.limitKmh = null;
      mem.route = null;
      mem.signId = null;
    }
    final prevLat = mem.prevLat;
    final prevLng = mem.prevLng;
    final prevHeading = mem.prevHeading;
    if (speedKmh >= roadMinKmh &&
        heading != null &&
        prevLat != null &&
        prevLng != null &&
        prevHeading != null &&
        mem.prevSpeed >= roadMinKmh) {
      final seg = haversineM(prevLat, prevLng, lat, lng);
      if (seg > 0 && seg <= _passMaxSegM) {
        final hit = <(double, RoadSign)>[];
        for (final sign in _nearby(lat, lng)) {
          if (!_directionOk(heading, sign)) continue;
          final prev = _alongCross(prevLat, prevLng, prevHeading, sign.lat, sign.lng);
          final now = _alongCross(lat, lng, heading, sign.lat, sign.lng);
          if (prev.$1 > _passAheadM &&
              now.$1 <= _passNowM &&
              math.min(prev.$2.abs(), now.$2.abs()) <= _passCrossM) {
            hit.add((now.$1, sign));
          }
        }
        if (hit.isNotEmpty) {
          hit.sort((a, b) => b.$1.compareTo(a.$1));
          final sign = hit.first.$2;
          mem.limitKmh = sign.limitKmh;
          mem.route = sign.route;
          mem.signId = sign.id;
        }
      }
    }
    mem.prevLat = lat;
    mem.prevLng = lng;
    mem.prevHeading = heading;
    mem.prevSpeed = speedKmh;
    return mem.limitKmh;
  }
}

bool _directionOk(double heading, RoadSign sign) {
  if (sign.bidir || sign.headingDeg == null) return true;
  return smallestAngle(heading, sign.headingDeg!) <= coneFor(sign.headingDeg!);
}

(double, double) _alongCross(double lat, double lng, double heading, double slat, double slng) {
  final dist = haversineM(lat, lng, slat, slng);
  if (dist < 0.5) return (0, 0);
  final delta = (bearingDeg(lat, lng, slat, slng) - heading + 540) % 360 - 180;
  final rad = delta * math.pi / 180;
  return (dist * math.cos(rad), dist * math.sin(rad));
}

double _distPointSeg(double lat, double lng, double alat, double alng, double blat, double blng) {
  final cos = math.cos(lat * math.pi / 180);
  final ax = (alng - lng) * 111320 * cos;
  final ay = (alat - lat) * 110540;
  final bx = (blng - lng) * 111320 * cos;
  final by = (blat - lat) * 110540;
  final abx = bx - ax;
  final aby = by - ay;
  final ab2 = abx * abx + aby * aby;
  if (ab2 < 1) return math.sqrt(ax * ax + ay * ay);
  final t = math.max(0.0, math.min(1.0, -(ax * abx + ay * aby) / ab2));
  final cx = ax + abx * t;
  final cy = ay + aby * t;
  return math.sqrt(cx * cx + cy * cy);
}
