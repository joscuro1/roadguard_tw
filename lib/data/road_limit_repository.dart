import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'road_limit.dart';

class RoadLimitRepository {
  RoadLimitIndex? index;
  Future<void>? _loading;

  Future<void> ensureLoaded() {
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString('app/src/main/assets/road_limits.txt');
      final signs = await compute(parseRoadLimitText, raw);
      index = RoadLimitIndex(signs);
    } catch (_) {
      index = RoadLimitIndex(const []);
    }
  }
}