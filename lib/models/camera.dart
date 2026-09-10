enum CameraSource { npa7320, freeway13940, user }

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

  factory Camera.fromJson(Map<String, dynamic> json) {
    return Camera(
      id: json['id'] as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      heading: (json['heading'] as num?)?.toDouble(),
      bidir: json['bidir'] as bool? ?? false,
      limitKph: (json['limit_kph'] as num?)?.round(),
      road: json['road'] as String?,
      city: json['city'] as String?,
      source: parseSource(json['source'] as String?),
      updatedAt: json['updated_at'] as String? ?? '',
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
        'updated_at': updatedAt,
      };

  static CameraSource parseSource(String? raw) {
    switch (raw) {
      case 'freeway_13940':
        return CameraSource.freeway13940;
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
      case CameraSource.user:
        return 'user';
      case CameraSource.npa7320:
        return 'npa_7320';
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
