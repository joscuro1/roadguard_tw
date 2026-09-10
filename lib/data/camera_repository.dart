import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/camera.dart';
import 'geo.dart';

const _degPerM = 1 / 111000;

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
    final raw = await rootBundle.loadString('assets/data/cameras.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final cams = (data['cameras'] as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(Camera.fromJson)
        .toList();
    snapshot = CameraSnapshot(
      updatedAt: data['updated_at'] as String? ?? '2026-08-29',
      credit: 'National Police Agency open data',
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
      if ((cam.lat - lat).abs() > pad) continue;
      if ((cam.lng - lng).abs() > pad * 1.2) continue;
      if (haversineM(lat, lng, cam.lat, cam.lng) <= radiusM + 80) {
        out.add(cam);
      }
    }
    return out;
  }
}
