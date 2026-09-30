enum CameraSource { npa7320, freeway13940, redlight100856, user, tySpeed, override }

enum CameraKind { fixed, freeway, junction }

class Camera {
  const Camera({
    required this.id,
    required this.lat,
    required this.lng,
    required this.heading,
    required this.bidir,
    required this.limitKph,
    required this.road,
    required this.city,
    required this.source,
    required this.updatedAt,
    this.kind,
    this.zonePoint = false,
    this.hudLabel,
    this.voiceZh,
    this.dedupeM,
    this.direct = '',
  });

  final String id;
  final double lat;
  final double lng;
  final double? heading;
  final bool bidir;
  final int? limitKph;
  final String? road;
  final String? city;
  final CameraSource source;
  final String updatedAt;
  final CameraKind? kind;
  /// Official average-zone pin. One coordinate, not a corridor.
  final bool zonePoint;
  final String? hudLabel;
  final String? voiceZh;
  final int? dedupeM;
  /// Official 拍攝方向 token from the file (N, S, both, 北上, …).
  final String direct;

  CameraKind get resolvedKind {
    if (kind != null) return kind!;
    switch (source) {
      case CameraSource.freeway13940:
        return CameraKind.freeway;
      case CameraSource.redlight100856:
        return CameraKind.junction;
      case CameraSource.npa7320:
      case CameraSource.user:
      case CameraSource.tySpeed:
      case CameraSource.override:
        return CameraKind.fixed;
    }
  }

  factory Camera.fromJson(Map<String, dynamic> json) {
    final source = parseSource(json['source'] as String?);
    final typeRaw = json['kind'] as String? ?? json['type'] as String?;
    return Camera(
      id: json['id'] as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      heading: headingToDeg(json['heading']),
      bidir: json['bidir'] as bool? ?? _bidirFromHeading(json['heading']),
      limitKph: (json['limit_kph'] as num?)?.round(),
      road: json['road'] as String? ?? json['name'] as String?,
      city: json['city'] as String?,
      source: source,
      updatedAt: json['updated_at'] as String? ?? '',
      kind: parseKind(typeRaw, source),
      zonePoint: json['point_type'] == 'AVERAGE_ZONE_POINT' || json['type'] == 'AVERAGE_ZONE_POINT',
      hudLabel: json['hud_label'] as String? ?? json['hud_label_zh'] as String?,
      voiceZh: json['voice_zh'] as String?,
      dedupeM: (json['dedupe_m'] as num?)?.toInt(),
      direct: directToken(json['heading']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'lat': lat,
        'lng': lng,
        'heading': heading,
        'bidir': bidir,
        'limit_kph': limitKph,
        'road': road,
        'city': city,
        'source': sourceKey(source),
        'kind': kindKey(resolvedKind),
        'updated_at': updatedAt,
      };

  static CameraSource parseSource(String? raw) {
    switch (raw) {
      case 'freeway_13940':
      case 'npa_13940':
        return CameraSource.freeway13940;
      case 'redlight_100856':
        return CameraSource.redlight100856;
      case 'user':
        return CameraSource.user;
      case 'ty_speed':
        return CameraSource.tySpeed;
      case 'override':
        return CameraSource.override;
      default:
        return CameraSource.npa7320;
    }
  }

  static String sourceKey(CameraSource s) {
    switch (s) {
      case CameraSource.freeway13940:
        return 'freeway_13940';
      case CameraSource.redlight100856:
        return 'redlight_100856';
      case CameraSource.user:
        return 'user';
      case CameraSource.tySpeed:
        return 'ty_speed';
      case CameraSource.override:
        return 'override';
      case CameraSource.npa7320:
        return 'npa_7320';
    }
  }

  static CameraKind parseKind(String? raw, CameraSource source) {
    switch (raw) {
      case 'junction':
      case 'redlight':
        return CameraKind.junction;
      case 'freeway':
        return CameraKind.freeway;
      case 'fixed':
      case 'section':
      case 'tech':
      case 'mobile':
      case 'frequent':
        return CameraKind.fixed;
      default:
        if (source == CameraSource.freeway13940) return CameraKind.freeway;
        if (source == CameraSource.redlight100856) return CameraKind.junction;
        return CameraKind.fixed;
    }
  }

  static String kindKey(CameraKind k) {
    switch (k) {
      case CameraKind.junction:
        return 'junction';
      case CameraKind.freeway:
        return 'freeway';
      case CameraKind.fixed:
        return 'fixed';
    }
  }

  static String directToken(dynamic raw) {
    if (raw == null || raw is num) return '';
    return raw.toString();
  }

  static double? headingToDeg(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    switch (raw.toString()) {
      case 'N':
        return 0;
      case 'E':
        return 90;
      case 'S':
        return 180;
      case 'W':
        return 270;
      default:
        return null;
    }
  }

  static bool _bidirFromHeading(dynamic raw) {
    final s = raw?.toString();
    return s == 'both' || s == 'unknown' || s == null;
  }
}

class GpsFix {
  const GpsFix({
    required this.lat,
    required this.lng,
    required this.speedKmh,
    required this.heading,
    required this.accuracyM,
    required this.timestamp,
  });

  final double lat;
  final double lng;
  final double speedKmh;
  final double? heading;
  final double? accuracyM;
  final int timestamp;
}

class UserCameraDraft {
  const UserCameraDraft({
    required this.road,
    required this.lat,
    required this.lng,
    required this.limitKph,
    required this.heading,
    required this.bidir,
  });

  final String road;
  final double lat;
  final double lng;
  final int? limitKph;
  final double? heading;
  final bool bidir;
}

class CameraSnapshot {
  const CameraSnapshot({
    required this.updatedAt,
    required this.credit,
    required this.count,
    required this.cameras,
  });

  final String updatedAt;
  final String credit;
  final int count;
  final List<Camera> cameras;
}
