import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/camera.dart';

const passStopMs = 3000;

class PassEntry {
  const PassEntry({
    required this.cameraId,
    required this.rideId,
    required this.atMs,
    required this.name,
    required this.typeLabel,
    required this.limitKph,
    required this.aheadM,
    required this.calls,
  });

  final String cameraId;
  final String rideId;
  final int atMs;
  final String name;
  final String typeLabel;
  final int? limitKph;
  final int aheadM;
  final int calls;

  PassEntry copyWith({int? calls}) => PassEntry(
        cameraId: cameraId,
        rideId: rideId,
        atMs: atMs,
        name: name,
        typeLabel: typeLabel,
        limitKph: limitKph,
        aheadM: aheadM,
        calls: calls ?? this.calls,
      );

  Map<String, dynamic> toJson() => {
        'cameraId': cameraId,
        'rideId': rideId,
        'atMs': atMs,
        'name': name,
        'typeLabel': typeLabel,
        'limitKph': limitKph,
        'aheadM': aheadM,
        'calls': calls,
      };

  factory PassEntry.fromJson(Map<String, dynamic> json) => PassEntry(
        cameraId: json['cameraId'] as String? ?? '',
        rideId: json['rideId'] as String? ?? '',
        atMs: (json['atMs'] as num?)?.toInt() ?? 0,
        name: json['name'] as String? ?? '測速點',
        typeLabel: json['typeLabel'] as String? ?? '固定',
        limitKph: (json['limitKph'] as num?)?.toInt(),
        aheadM: (json['aheadM'] as num?)?.toInt() ?? 0,
        calls: (json['calls'] as num?)?.toInt() == 2 ? 2 : 1,
      );
}

String passTypeLabel(Camera cam) {
  final road = cam.road ?? '';
  if (road.contains('區間')) return '區間';
  if (cam.resolvedKind == CameraKind.junction || road.contains('闖紅燈')) return '闖紅燈';
  if (road.contains('科技')) return '科技執法';
  return '固定';
}

String passClock(int atMs, {required bool thisRide}) {
  final t = DateTime.fromMillisecondsSinceEpoch(atMs);
  final hh = t.hour.toString().padLeft(2, '0');
  final mm = t.minute.toString().padLeft(2, '0');
  final clock = '$hh:$mm';
  if (thisRide) return clock;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  if (day == today) return clock;
  if (day == today.subtract(const Duration(days: 1))) return '昨天 $clock';
  return '${t.month}/${t.day} $clock';
}

String passLine(PassEntry row, {required bool thisRide}) {
  final limit = row.limitKph == null ? '速限 —' : '速限 ${row.limitKph}';
  final calls = row.calls == 2 ? '叫兩次' : '叫一次';
  final when = passClock(row.atMs, thisRide: thisRide);
  return '$when · ${row.name} · ${row.typeLabel} · $limit · 提前 ${row.aheadM}m · $calls';
}

class PassLog extends ChangeNotifier {
  static const _key = 'pass_log_v1';
  final List<PassEntry> entries = [];

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      entries
        ..clear()
        ..addAll(list.whereType<Map>().map((e) => PassEntry.fromJson(Map<String, dynamic>.from(e))));
      notifyListeners();
    } catch (_) {}
  }

  Future<void> note({
    required String rideId,
    required String cameraId,
    required String name,
    required String typeLabel,
    required int? limitKph,
    required int aheadM,
    required int calls,
    required int atMs,
  }) async {
    final i = entries.indexWhere((e) => e.rideId == rideId && e.cameraId == cameraId);
    if (i >= 0) {
      if (calls <= entries[i].calls) return;
      entries[i] = entries[i].copyWith(calls: calls);
    } else {
      entries.insert(
        0,
        PassEntry(
          cameraId: cameraId,
          rideId: rideId,
          atMs: atMs,
          name: name,
          typeLabel: typeLabel,
          limitKph: limitKph,
          aheadM: aheadM,
          calls: calls <= 1 ? 1 : 2,
        ),
      );
      if (entries.length > 80) entries.removeRange(80, entries.length);
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(entries.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }
}
