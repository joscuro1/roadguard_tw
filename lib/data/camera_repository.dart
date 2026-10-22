import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/camera.dart';
import 'direction_table.dart';
import 'geo.dart';

const _degPerM = 1 / 111000;

@pragma('vm:entry-point')
dynamic decodeAssetJson(String raw) => jsonDecode(raw);

class CameraRepository {
  List<Camera> _cameras = [];
  CameraSnapshot? snapshot;
  bool _loaded = false;

  int get size => _cameras.length;
  int get officialCount => _cameras.length;
  String get updatedAt => snapshot?.updatedAt ?? '2026-08-29';
  String get credit => 'National Police Agency open data';

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final raw = await rootBundle.loadString('app/src/main/assets/cameras.json');
    final decoded = await compute(decodeAssetJson, raw);
    final List<dynamic> list;
    String updated = '2026-08-29';
    if (decoded is List) {
      list = decoded;
      for (final item in list) {
        if (item is Map) {
          final u = item['updated_at'];
          if (u is String && u.compareTo(updated) > 0) updated = u;
        }
      }
    } else if (decoded is Map) {
      final data = Map<String, dynamic>.from(decoded);
      list = data['cameras'] as List<dynamic>? ?? const [];
      updated = data['updated_at'] as String? ?? updated;
    } else {
      list = const [];
    }
    final cams = <Camera>[];
    for (final item in list) {
      if (item is! Map) continue;
      try {
        cams.add(Camera.fromJson(Map<String, dynamic>.from(item)));
      } catch (_) {}
    }
    try {
      final table = DirectionTable.parse(
        await rootBundle.loadString('app/src/main/assets/direction_table_v2.csv'),
      );
      for (var i = 0; i < cams.length; i++) {
        cams[i] = table.apply(cams[i]);
      }
    } catch (_) {}
    for (final pin in hsinchuZonePins) {
      if (cams.every((cam) => cam.id != pin.id)) cams.add(pin);
    }
    snapshot = CameraSnapshot(
      updatedAt: updated,
      credit: 'National Police Agency / Taoyuan City open data',
      count: cams.length,
      cameras: cams,
    );
    _cameras = cams;
    _loaded = true;
  }

  List<Camera> nearby(double lat, double lng, double radiusM) {
    final pad = (radiusM + 80) * _degPerM;
    final out = <Camera>[];
    for (final cam in _cameras) {
      if (cam.excludeFromHud) continue;
      if (!cam.hudVisible && cam.clusterId.isEmpty) continue;
      if ((cam.lat - lat).abs() > pad) continue;
      if ((cam.lng - lng).abs() > pad * 1.2) continue;
      if (haversineM(lat, lng, cam.lat, cam.lng) <= radiusM + 80) {
        out.add(cam);
      }
    }
    return out;
  }
}

/// Official 172950 rows. zones stay empty. Do not invent the other end.
const hsinchuZonePins = <Camera>[
  Camera(
    id: 'hsz-sse-1',
    lat: 24.703494,
    lng: 121.047095,
    heading: null,
    bidir: true,
    limitKph: 60,
    road: '台3線 82.2K–84.3K',
    city: '新竹縣',
    source: CameraSource.npa7320,
    updatedAt: '2026-09-26',
    zonePoint: true,
    hudLabel: '區間測速',
    voiceZh: '前方區間測速',
  ),
  Camera(
    id: 'hsz-sse-2',
    lat: 24.877896,
    lng: 120.954688,
    heading: null,
    bidir: true,
    limitKph: 60,
    road: '台15線 鳳鼻尾隧道 66.3K–69.5K',
    city: '新竹縣',
    source: CameraSource.npa7320,
    updatedAt: '2026-09-26',
    zonePoint: true,
    hudLabel: '區間測速',
    voiceZh: '前方區間測速',
    dedupeM: 250,
  ),
];
