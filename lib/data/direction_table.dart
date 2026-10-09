import '../models/camera.dart';

class _Rule {
  const _Rule(this.pattern, this.exact, this.cls, this.heading, this.cone);
  final String pattern;
  final bool exact;
  final String cls;
  final double? heading;
  final double? cone;
}

/// Official 拍攝方向 table. Replacing the CSV retargets alerts without a code change.
class DirectionTable {
  DirectionTable(this._rules);
  final List<_Rule> _rules;

  static DirectionTable parse(String csv) {
    final rules = <_Rule>[];
    final lines = csv.split(RegExp(r'\r?\n'));
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final parts = line.split(',');
      if (parts.length < 3) continue;
      rules.add(_Rule(
        parts[0],
        parts[1] == 'exact',
        parts[2],
        parts.length > 3 && parts[3].isNotEmpty ? double.tryParse(parts[3]) : null,
        parts.length > 4 && parts[4].isNotEmpty ? double.tryParse(parts[4]) : null,
      ));
    }
    return DirectionTable(rules);
  }

  Camera apply(Camera cam) {
    if (cam.zonePoint || cam.direct.isEmpty) return cam;
    final rule = _match(cam.direct);
    if (rule == null) return cam;
    final heading = rule.cls == 'HEADING' ? rule.heading : null;
    return Camera(
      id: cam.id,
      lat: cam.lat,
      lng: cam.lng,
      heading: heading,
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
    );
  }

  _Rule? _match(String direct) {
    final text = direct.trim();
    if (text.contains('區間')) {
      return const _Rule('區間', false, 'AMBIGUOUS', null, null);
    }
    if (text.contains('南向') && text.contains('北向') && text.contains(RegExp(r'\d'))) {
      return const _Rule('limit', false, 'AMBIGUOUS', null, null);
    }
    for (final rule in _rules) {
      if (rule.exact) {
        if (text == rule.pattern) return rule;
      } else if (text.contains(rule.pattern)) {
        return rule;
      }
    }
    return null;
  }
}
