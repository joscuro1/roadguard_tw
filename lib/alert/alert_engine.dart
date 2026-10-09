import 'dart:math' as math;

import '../data/camera_kind.dart';
import '../data/geo.dart';
import '../models/camera.dart';
import '../settings/app_settings.dart';

const aheadDeg = 50.0;
const directionMinKmh = 12.0;
const passBehindDeg = 100.0;
const voiceApproachM = 500.0;
const voiceReminderM = 200.0;
const minVoiceSpeed = 15.0;
const cooldownMs = 60000;

class AlertViewState {
  const AlertViewState({
    required this.speedKmh,
    required this.gpsBars,
    required this.limitKph,
    required this.distanceM,
    required this.camera,
    required this.lowConfidence,
    required this.overLimit,
    required this.overBy,
    required this.pulseOver,
  });

  final int speedKmh;
  final int gpsBars;
  final int? limitKph;
  final int? distanceM;
  final Camera? camera;
  final bool lowConfidence;
  final bool overLimit;
  final int overBy;
  final bool pulseOver;
}

class VoiceEvent {
  const VoiceEvent({required this.kind, required this.text, required this.cameraId});
  final String kind;
  final String text;
  final String cameraId;
}

class SpokenRec {
  SpokenRec({this.approachAt, this.reminderAt});
  int? approachAt;
  int? reminderAt;
}

class AlertMemory {
  AlertMemory({Map<String, SpokenRec>? spoken, this.lastOverId})
      : spoken = spoken ?? {};
  final Map<String, SpokenRec> spoken;
  String? lastOverId;
  String? approachId;
  double? approachMin;
  final Set<String> passed = {};
}

int gpsBarsFromAccuracy(double? accuracyM) {
  if (accuracyM == null) return 1;
  if (accuracyM <= 10) return 4;
  if (accuracyM <= 25) return 3;
  if (accuracyM <= 50) return 2;
  return 1;
}

/// Official 拍攝方向 from direction_table_v2.
/// HEADING alerts only inside the cone (±60° cardinal, ±45° diagonal).
/// BOTH and AMBIGUOUS alert both ways. Below 12 km/h the cone is not applied.
String? directionFire({
  required double? gpsHeading,
  required double speedKmh,
  required Camera cam,
}) {
  if (cam.ambiguous) {
    if (speedKmh < directionMinKmh || gpsHeading == null) return 'low_speed_skip';
    return 'ambiguous';
  }
  if (cam.bidir || cam.heading == null) return 'bidirectional';
  if (speedKmh < directionMinKmh || gpsHeading == null) return 'low_speed_skip';
  final cone = cam.coneDeg ?? _coneFor(cam.heading!);
  if (smallestAngle(gpsHeading, cam.heading!) <= cone) return 'match';
  return null;
}

double _coneFor(double heading) {
  const diagonals = [45.0, 135.0, 225.0, 315.0];
  for (final deg in diagonals) {
    if (smallestAngle(heading, deg) <= 1) return 45;
  }
  return 60;
}

String fileDirectOf(Camera cam) {
  if (cam.direct.isNotEmpty) return cam.direct;
  if (cam.bidir || cam.heading == null) return 'both';
  final h = cam.heading!;
  if (smallestAngle(h, 0) <= 22) return 'N';
  if (smallestAngle(h, 90) <= 22) return 'E';
  if (smallestAngle(h, 180) <= 22) return 'S';
  if (smallestAngle(h, 270) <= 22) return 'W';
  return h.round().toString();
}

bool _isAhead(double? deviceHeading, double toCamera) {
  if (deviceHeading == null) return false;
  return smallestAngle(deviceHeading, toCamera) <= aheadDeg;
}

/// A pole on the next block is still inside a wide cone. Keep the one near this lane.
bool _onMyRoad(double distM, double angleDeg) {
  if (angleDeg > aheadDeg) return false;
  final cross = distM * math.sin(angleDeg * math.pi / 180);
  final maxCross = 50.0 + distM * 0.10;
  return cross <= maxCross;
}

bool _isJunction(Camera cam) =>
    cam.resolvedKind == CameraKind.junction || cam.source == CameraSource.redlight100856;

String _voiceCopy(double distanceM, int? limit, Camera cam) {
  if (cam.zonePoint) return cam.voiceZh ?? '前方區間測速';
  final d = (distanceM / 10).round() * 10;
  final clamped = d < 10 ? 10 : d;
  final label = _isJunction(cam) ? 'Junction camera' : 'Speed camera';
  var s = '$label ahead, $clamped meters';
  if (limit != null) s += ', limit $limit';
  return s;
}

String _reminderCopy(double distanceM, int? limit, Camera cam) {
  if (cam.zonePoint) return cam.voiceZh ?? '前方區間測速';
  final d = (distanceM / 10).round() * 10;
  final clamped = d < 10 ? 10 : d;
  final label = _isJunction(cam) ? 'Junction camera' : 'Speed camera';
  var s = '$label, $clamped meters';
  if (limit != null) s += ', limit $limit';
  return s;
}

/// Same-direction poles within 30 m are one strip. The lower limit that is
/// still in this list (vehicle filter already applied) wins. Opposite
/// directions stay separate. This is not the 鳳鼻 250 m rule.
List<Camera> collapseSameDirection(List<Camera> cams) {
  final drop = <String>{};
  for (var i = 0; i < cams.length; i++) {
    for (var j = i + 1; j < cams.length; j++) {
      final a = cams[i];
      final b = cams[j];
      if (a.zonePoint || b.zonePoint) continue;
      if (drop.contains(a.id) || drop.contains(b.id)) continue;
      if (haversineM(a.lat, a.lng, b.lat, b.lng) > 30) continue;
      if (!_sameWay(a, b)) continue;
      drop.add(_dupLoser(a, b).id);
    }
  }
  if (drop.isEmpty) return cams;
  return [for (final cam in cams) if (!drop.contains(cam.id)) cam];
}

bool _sameWay(Camera a, Camera b) {
  if (a.heading != null && b.heading != null) {
    return smallestAngle(a.heading!, b.heading!) <= 20;
  }
  return a.bidir && b.bidir && a.direct.isNotEmpty && a.direct == b.direct;
}

Camera _dupLoser(Camera a, Camera b) {
  final limitA = a.limitKph ?? 10000;
  final limitB = b.limitKph ?? 10000;
  if (limitA != limitB) return limitA < limitB ? b : a;
  return (a.sourceRow ?? 0) <= (b.sourceRow ?? 0) ? b : a;
}
List<Camera> collapseFengbiStrip(List<Camera> cams) {
  Camera? section;
  for (final cam in cams) {
    if (cam.id == 'hsz-sse-2') section = cam;
  }
  if (section == null) return cams;
  final cluster = (section.dedupeM ?? 250).toDouble();
  return [
    for (final cam in cams)
      if (cam.id == section.id ||
          cam.zonePoint ||
          haversineM(cam.lat, cam.lng, section.lat, section.lng) > cluster)
        cam,
  ];
}

class AlertResult {
  const AlertResult({
    required this.view,
    required this.voice,
    this.firedBecause,
    this.fileDirect,
    this.gpsHeading,
  });
  final AlertViewState view;
  final VoiceEvent? voice;
  final String? firedBecause;
  final String? fileDirect;
  final double? gpsHeading;
}

AlertResult evaluateAlert({
  required GpsFix fix,
  required List<Camera> nearby,
  required AppSettings settings,
  required AlertMemory memory,
}) {
  final radius = settings.alertDistanceM.toDouble();
  final eligible = <Camera>[];
  final distOf = <String, double>{};
  final lowOf = <String, bool>{};
  final whyOf = <String, String>{};

  for (final cam in nearby) {
    if (!cameraAllowed(cam, settings.vehicleMode, settings.elevatedOnly)) continue;
    final dist = haversineM(fix.lat, fix.lng, cam.lat, cam.lng);
    if (dist > radius) {
      memory.passed.remove(cam.id);
      continue;
    }
    if (memory.passed.contains(cam.id)) continue;
    if (memory.approachId == cam.id &&
        memory.approachMin != null &&
        dist < memory.approachMin! - 150) {
      continue;
    }
    final toCam = bearingDeg(fix.lat, fix.lng, cam.lat, cam.lng);
    final angle = fix.heading == null ? 180.0 : smallestAngle(fix.heading!, toCam);
    if (!_isAhead(fix.heading, toCam)) continue;
    if (!_onMyRoad(dist, angle)) continue;
    final why = directionFire(gpsHeading: fix.heading, speedKmh: fix.speedKmh, cam: cam);
    if (why == null) continue;
    eligible.add(cam);
    distOf[cam.id] = dist;
    lowOf[cam.id] = fix.heading == null;
    whyOf[cam.id] = why;
  }

  Camera? bestCam;
  double bestDist = 0;
  var bestLow = false;
  String? bestWhy;
  for (final cam in collapseFengbiStrip(collapseSameDirection(eligible))) {
    final dist = distOf[cam.id] ?? 0;
    if (bestCam == null || dist < bestDist) {
      bestCam = cam;
      bestDist = dist;
      bestLow = lowOf[cam.id] ?? false;
      bestWhy = whyOf[cam.id];
    }
  }

  if (bestCam != null) {
    final id = bestCam.id;
    if (memory.approachId == id) {
      if (memory.approachMin == null || bestDist < memory.approachMin!) {
        memory.approachMin = bestDist;
      }
    } else {
      memory.approachId = id;
      memory.approachMin = bestDist;
    }
  } else if (memory.approachId != null && fix.heading != null) {
    for (final cam in nearby) {
      if (cam.id != memory.approachId) continue;
      final dist = haversineM(fix.lat, fix.lng, cam.lat, cam.lng);
      final angle = smallestAngle(
        fix.heading!,
        bearingDeg(fix.lat, fix.lng, cam.lat, cam.lng),
      );
      final minD = memory.approachMin ?? dist;
      if (angle > passBehindDeg && minD <= 200) {
        memory.passed.add(cam.id);
        memory.approachId = null;
        memory.approachMin = null;
      }
      break;
    }
  }

  final speed = fix.speedKmh < 0 ? 0 : fix.speedKmh.round();
  final overLimit = bestCam != null && bestCam.limitKph != null && speed > bestCam.limitKph!;
  final overBy = bestCam != null && bestCam.limitKph != null ? speed - bestCam.limitKph! : 0;
  final pulseOver = overLimit && memory.lastOverId != bestCam!.id;

  memory.lastOverId = overLimit && bestCam != null ? bestCam.id : (overLimit ? memory.lastOverId : null);

  VoiceEvent? voice;
  if (bestCam != null) {
    final cam = bestCam;
    final dist = bestDist;
    final graceOk = cam.limitKph != null ? speed <= cam.limitKph! + settings.graceKmh : false;
    final canVoice = settings.voiceEnabled && speed >= minVoiceSpeed && !graceOk;
    if (canVoice) {
      final rec = memory.spoken[cam.id] ?? SpokenRec();
      final now = fix.timestamp;
      final approachLine = voiceApproachM < radius ? voiceApproachM : radius;
      if (dist <= approachLine && rec.approachAt == null) {
        final last = rec.reminderAt ?? 0;
        if (now - last > cooldownMs) {
          voice = VoiceEvent(kind: 'approach', text: _voiceCopy(dist, cam.limitKph, cam), cameraId: cam.id);
          rec.approachAt = now;
          memory.spoken[cam.id] = rec;
        }
      } else if (dist <= voiceReminderM && rec.approachAt != null && rec.reminderAt == null) {
        voice = VoiceEvent(kind: 'reminder', text: _reminderCopy(dist, cam.limitKph, cam), cameraId: cam.id);
        rec.reminderAt = now;
        memory.spoken[cam.id] = rec;
      }
    }
    if (dist > radius + 120) {
      memory.spoken.remove(cam.id);
    }
  }

  final now = fix.timestamp;
  final stale = <String>[];
  memory.spoken.forEach((id, rec) {
    final t = rec.reminderAt ?? rec.approachAt ?? 0;
    if (now - t > cooldownMs * 5 && (bestCam == null || bestCam.id != id)) {
      stale.add(id);
    }
  });
  for (final id in stale) {
    memory.spoken.remove(id);
  }

  return AlertResult(
    view: AlertViewState(
      speedKmh: speed,
      gpsBars: gpsBarsFromAccuracy(fix.accuracyM),
      limitKph: bestCam?.limitKph,
      distanceM: bestCam != null ? bestDist.round() : null,
      camera: bestCam,
      lowConfidence: bestLow,
      overLimit: overLimit,
      overBy: overBy,
      pulseOver: pulseOver,
    ),
    voice: voice,
    firedBecause: bestWhy,
    fileDirect: bestCam == null ? null : fileDirectOf(bestCam),
    gpsHeading: bestCam == null ? null : fix.heading,
  );
}
