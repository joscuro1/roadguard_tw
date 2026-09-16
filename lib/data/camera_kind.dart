import '../models/camera.dart';
import '../settings/app_settings.dart';

final _freewayRe = RegExp(r'國道|高速公路');
final _expressRe = RegExp(r'快速道路|快速公路|西濱|台(?:61|62|64|65|66|68|72|74|76|78|82|84|86|88)(?:線)?');
final _slowRe = RegExp(r'慢車道|機慢車');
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
  final text = '${cam.road ?? ''}${cam.city ?? ''}';
  final freeway = cam.source == CameraSource.freeway13940 || _freewayRe.hasMatch(text);
  final expressway = _expressRe.hasMatch(text);
  final slowLane = _slowRe.hasMatch(text);
  final fastLane = _fastLaneRe.hasMatch(text) && !slowLane;
  final underBridge = _underRe.hasMatch(text);
  final namedElevated = _elevatedRe.hasMatch(text) && !underBridge;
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
