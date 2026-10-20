import 'dart:convert';

import 'package:flutter/services.dart';

import 'road_limit.dart';

class RoadLimitRepository {
  RoadLimitIndex? index;

  Future<void> ensureLoaded() async {
    if (index != null) return;
    try {
      final raw = await rootBundle.loadString('app/src/main/assets/road_limits.json');
      final decoded = jsonDecode(raw);
      final list = decoded is Map<String, dynamic> ? decoded['signs'] as List<dynamic>? : null;
      final signs = (list ?? const []).whereType<Map<String, dynamic>>().map(RoadSign.fromJson).toList();
      index = RoadLimitIndex(signs);
    } catch (_) {
      index = RoadLimitIndex(const []);
    }
  }
}
