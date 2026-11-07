import '../models/camera.dart';
import '../settings/app_settings.dart';

final _freewayRe = RegExp(r'國道|高速公路(?!口)');
final _expressRe = RegExp(r'快速道路|快速公路');
final _slowRe = RegExp(r'慢車道|外側|機慢車');
final _fastLaneRe = RegExp(r'快車道');
final _elevatedRe = RegExp(r'高架');
final _underRe = RegExp(r'橋下|下橋處|高架道下|高架下');

class CameraFlags {
  const CameraFlags({
    required this.freeway,
    required this.expressway,
    required this.slowLane,
    required this.fastLane,
    required this.elevated,
    required this.underBridge,
  });

  final bool freeway;
  final bool expressway;
  final bool slowLane;
  final bool fastLane;
  final bool elevated;
  final bool underBridge;
}

CameraFlags cameraFlags(Camera cam) {
  final place = '${cam.road ?? ''}${cam.city ?? ''}';
  final lanes = '$place${cam.direct}';
  final freeway = cam.source == CameraSource.freeway13940 || _freewayRe.hasMatch(place);
  final expressway = _expressRe.hasMatch(place);
  final slowLane = _slowRe.hasMatch(lanes);
  final fastLane = _fastLaneRe.hasMatch(lanes) && !slowLane;
  final underBridge = _underRe.hasMatch(place);
  final namedElevated = _elevatedRe.hasMatch(place) && !underBridge;
  final elevated = namedElevated || freeway || expressway;
  return CameraFlags(
    freeway: freeway,
    expressway: expressway,
    slowLane: slowLane,
    fastLane: fastLane,
    elevated: elevated,
    underBridge: underBridge,
  );
}

bool cameraAllowed(Camera cam, VehicleMode vehicleMode, bool elevatedOnly) {
  if (cam.resolvedKind == CameraKind.junction) {
    if (elevatedOnly) return false;
    return true;
  }
  final f = cameraFlags(cam);
  if (elevatedOnly && (!f.elevated || f.underBridge)) return false;
  switch (vehicleMode) {
    case VehicleMode.car:
      return !f.slowLane;
    case VehicleMode.motorcycle:
      return !f.freeway;
    case VehicleMode.scooter:
      return !f.freeway && !f.expressway && !f.fastLane;
    case VehicleMode.full:
      return true;
  }
}
