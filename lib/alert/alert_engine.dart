import '../data/camera_kind.dart';
import '../data/geo.dart';
import '../models/camera.dart';
import '../settings/app_settings.dart';

const aheadDeg = 75.0;
const headingMatchDeg = 60.0;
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

bool _headingMatches(double deviceHeading, Camera cam, bool myDirectionOnly) {
  if (cam.heading == null) return true;
  final a = smallestAngle(deviceHeading, cam.heading!);
  if (a <= headingMatchDeg) return true;
  if (!myDirectionOnly &&
      cam.bidir &&
      smallestAngle(deviceHeading, (cam.heading! + 180) % 360) <= headingMatchDeg) {
    return true;
  }
  return false;
}

bool _isAhead(double? deviceHeading, double toCamera) {
  if (deviceHeading == null) return false;
  return smallestAngle(deviceHeading, toCamera) <= aheadDeg;
}

bool _isJunction(Camera cam) =>
    cam.resolvedKind == CameraKind.junction || cam.source == CameraSource.redlight100856;

String _voiceCopy(double distanceM, int? limit, {required bool junction}) {
  final d = (distanceM / 10).round() * 10;
  final clamped = d < 10 ? 10 : d;
  final label = junction ? 'Junction camera' : 'Speed camera';
  var s = '$label ahead, $clamped meters';
  if (limit != null) s += ', limit $limit';
  return s;
}

String _reminderCopy(double distanceM, int? limit, {required bool junction}) {
  final d = (distanceM / 10).round() * 10;
  final clamped = d < 10 ? 10 : d;
  final label = junction ? 'Junction camera' : 'Speed camera';
  var s = '$label, $clamped meters';
  if (limit != null) s += ', limit $limit';
  return s;
}

class AlertResult {
  const AlertResult({required this.view, required this.voice});
  final AlertViewState view;
  final VoiceEvent? voice;
}

AlertResult evaluateAlert({
  required GpsFix fix,
  required List<Camera> nearby,
  required AppSettings settings,
  required AlertMemory memory,
}) {
  final radius = settings.alertDistanceM.toDouble();
  Camera? bestCam;
  double bestDist = 0;
  var bestLow = false;

  for (final cam in nearby) {
    if (!cameraAllowed(cam, settings.vehicleMode, settings.elevatedOnly)) continue;
    final dist = haversineM(fix.lat, fix.lng, cam.lat, cam.lng);
    if (dist > radius) {
      memory.passed.remove(cam.id);
      continue;
    }
    if (memory.passed.contains(cam.id)) continue;
    final toCam = bearingDeg(fix.lat, fix.lng, cam.lat, cam.lng);
    if (!_isAhead(fix.heading, toCam)) continue;
    if (fix.heading != null && !_headingMatches(fix.heading!, cam, settings.myDirectionOnly)) continue;
    if (bestCam == null || dist < bestDist) {
      bestCam = cam;
      bestDist = dist;
      bestLow = fix.heading == null;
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
    final minD = memory.approachMin ?? bestDist;
    // At the pole, or the distance is climbing again: you already passed it.
    if (bestDist <= 28 || (minD <= 45 && bestDist > minD + 25)) {
      memory.passed.add(id);
      memory.approachId = null;
      memory.approachMin = null;
      bestCam = null;
      bestDist = 0;
      bestLow = false;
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
          voice = VoiceEvent(kind: 'approach', text: _voiceCopy(dist, cam.limitKph, junction: _isJunction(cam)), cameraId: cam.id);
          rec.approachAt = now;
          memory.spoken[cam.id] = rec;
        }
      } else if (dist <= voiceReminderM && rec.approachAt != null && rec.reminderAt == null) {
        voice = VoiceEvent(kind: 'reminder', text: _reminderCopy(dist, cam.limitKph, junction: _isJunction(cam)), cameraId: cam.id);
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
  );
}
