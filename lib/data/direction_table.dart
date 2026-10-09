import '../models/camera.dart';

class _Rule {
  const _Rule(this.cls, this.heading, this.cone);
  final String cls;
  final double? heading;
  final double? cone;
}

/// Official direction_table_v2.csv. Exact match after trim. Unknown text alerts both ways.
class DirectionTable {
  DirectionTable(this._byDirect);
  final Map<String, _Rule> _byDirect;

  static const _ambiguous = _Rule('AMBIGUOUS', null, null);

  static DirectionTable parse(String csv) {
    final byDirect = <String, _Rule>{};
    final lines = csv.split(RegExp(r'\r?\n'));
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) continue;
      final parts = line.split(',');
      if (parts.length < 3) continue;
      final key = parts[0].trim();
      if (key.isEmpty || key == 'direct_raw') continue;
      final cls = parts[1].trim();
      final heading = parts.length > 2 && parts[2].trim().isNotEmpty ? double.tryParse(parts[2].trim()) : null;
      final cone = parts.length > 3 && parts[3].trim().isNotEmpty ? double.tryParse(parts[3].trim()) : null;
      byDirect[key] = _Rule(cls, cls == 'HEADING' ? heading : null, cls == 'HEADING' ? cone : null);
    }
    return DirectionTable(byDirect);
  }

  Camera apply(Camera cam) {
    if (cam.zonePoint) return cam;
    final rule = _byDirect[cam.direct.trim()] ?? _ambiguous;
    return Camera(
      id: cam.id,
      lat: cam.lat,
      lng: cam.lng,
      heading: rule.heading,
      bidir: rule.cls == 'BOTH' || rule.cls == 'AMBIGUOUS',
      limitKph: cam.limitKph,
      road: cam.road,
      city: cam.city,
      source: cam.source,
      updatedAt: cam.updatedAt,
      kind: cam.kind,
      zonePoint: cam.zonePoint,
      hudLabel: cam.hudLabel,
      voiceZh: cam.voiceZh,
      dedupeM: cam.dedupeM,
      direct: cam.direct,
      hudVisible: cam.hudVisible,
      reasonCodes: cam.reasonCodes,
      directionClass: rule.cls,
      coneDeg: rule.cone,
      sourceDataset: cam.sourceDataset,
      sourceRow: cam.sourceRow,
      cardSource: cam.cardSource,
      ambiguous: rule.cls == 'AMBIGUOUS',
      clusterId: cam.clusterId,
      excludeFromHud: cam.excludeFromHud,
      coordFlag: cam.coordFlag,
    );
  }
}
