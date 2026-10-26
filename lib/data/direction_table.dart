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

  /// cameras.json written by map_cameras.py can carry only a compass token
  /// (N / E / S / W / both) instead of the official 拍攝方向 text. Keep those
  /// one-way instead of dropping them to "ambiguous" (alerts from every side).
  _Rule _ruleFor(Camera cam) {
    final key = cam.direct.trim();
    final hit = _byDirect[key];
    if (hit != null) return hit;
    switch (key) {
      case 'N':
        return const _Rule('HEADING', 0, 60);
      case 'E':
        return const _Rule('HEADING', 90, 60);
      case 'S':
        return const _Rule('HEADING', 180, 60);
      case 'W':
        return const _Rule('HEADING', 270, 60);
      case 'both':
        return const _Rule('BOTH', null, null);
    }
    return _ambiguous;
  }

  Camera apply(Camera cam) {
    if (cam.zonePoint) return cam;
    final rule = _ruleFor(cam);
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
