enum CameraSource { npa7320, freeway13940, redlight100856, user }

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

  CameraKind get resolvedKind {
    if (kind != null) return kind!;
    switch (source) {
      case CameraSource.freeway13940:
        return CameraKind.freeway;
      case CameraSource.redlight100856:
        return CameraKind.junction;
      case CameraSource.npa7320:
      case CameraSource.user:
        return CameraKind.fixed;
    }
  }

  factory Camera.fromJson(Map<String, dynamic> json) {
    final source = parseSource(json['source'] as String?);
    return Camera(
      id: json['id'] as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      heading: (json['heading'] as num?)?.toDouble(),
      bidir: json['bidir'] as bool? ?? false,
      limitKph: (json['limit_kph'] as num?)?.round(),
      road: json['road'] as String?,
      city: json['city'] as String?,
      source: source,
      updatedAt: json['updated_at'] as String? ?? '',
      kind: parseKind(json['kind'] as String?, source),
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
        return CameraSource.freeway13940;
      case 'redlight_100856':
        return CameraSource.redlight100856;
      case 'user':
        return CameraSource.user;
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
      case CameraSource.npa7320:
        return 'npa_7320';
    }
  }

  static CameraKind parseKind(String? raw, CameraSource source) {
    switch (raw) {
      case 'junction':
        return CameraKind.junction;
      case 'freeway':
        return CameraKind.freeway;
      case 'fixed':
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
