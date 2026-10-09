import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/camera.dart';
import 'geo.dart';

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
    this.check = 'unsure',
    this.tripId = '',
    this.fileDirect = '',
    this.gpsHeading,
    this.firedBecause = '',
    this.note = '',
  });

  final String cameraId;
  final String rideId;
  final int atMs;
  final String name;
  final String typeLabel;
  final int? limitKph;
  final int aheadM;
  final int calls;
  /// 有桿 seen, 沒看到 missed, 不確定 unsure. A miss does not delete the row.
  final String check;
  final String tripId;
  /// Official 拍攝方向 token.
  final String fileDirect;
  final double? gpsHeading;
  /// match | bidirectional | low_speed_skip
  final String firedBecause;
  /// 反向 when a wrong-way beep is marked 沒看到.
  final String note;

  PassEntry copyWith({int? calls, String? check, String? note}) => PassEntry(
        cameraId: cameraId,
        rideId: rideId,
        atMs: atMs,
        name: name,
        typeLabel: typeLabel,
        limitKph: limitKph,
        aheadM: aheadM,
        calls: calls ?? this.calls,
        check: check ?? this.check,
        tripId: tripId,
        fileDirect: fileDirect,
        gpsHeading: gpsHeading,
        firedBecause: firedBecause,
        note: note ?? this.note,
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
        'check': check,
        'tripId': tripId,
        'file_direct': fileDirect,
        'gps_heading': gpsHeading,
        'fired_because': firedBecause,
        'note': note,
      };

  factory PassEntry.fromJson(Map<String, dynamic> json) => PassEntry(
        cameraId: json['cameraId'] as String? ?? '',
        rideId: json['rideId'] as String? ?? '',
        atMs: (json['atMs'] as num?)?.toInt() ?? 0,
        name: json['name'] as String? ?? 'Camera',
        typeLabel: json['typeLabel'] as String? ?? 'Fixed',
        limitKph: (json['limitKph'] as num?)?.toInt(),
        aheadM: (json['aheadM'] as num?)?.toInt() ?? 0,
        calls: (json['calls'] as num?)?.toInt() == 2 ? 2 : 1,
        check: json['check'] as String? ?? 'unsure',
        tripId: json['tripId'] as String? ?? json['rideId'] as String? ?? '',
        fileDirect: json['file_direct'] as String? ?? '',
        gpsHeading: (json['gps_heading'] as num?)?.toDouble(),
        firedBecause: json['fired_because'] as String? ?? '',
        note: json['note'] as String? ?? '',
      );
}

String passTypeLabel(Camera cam) {
  final road = cam.road ?? '';
  if (road.contains('區間')) return 'Section';
  if (cam.resolvedKind == CameraKind.junction || road.contains('闖紅燈')) return 'Red light';
  if (road.contains('科技')) return 'Tech';
  return 'Fixed';
}

String passTypeEn(String raw) {
  switch (raw) {
    case '區間':
    case 'Section':
      return 'Section';
    case '闖紅燈':
    case 'Red light':
      return 'Red light';
    case '科技執法':
    case 'Tech':
      return 'Tech';
    case '固定':
    case 'Fixed':
      return 'Fixed';
    default:
      return raw;
  }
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
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday $clock';
  return '${t.month}/${t.day} $clock';
}

String passLine(PassEntry row, {required bool thisRide}) {
  final limit = row.limitKph == null ? 'Limit —' : 'Limit ${row.limitKph}';
  final calls = row.calls == 2 ? 'Called twice' : 'Called once';
  final when = passClock(row.atMs, thisRide: thisRide);
  final gps = row.gpsHeading == null ? '—' : '${row.gpsHeading!.round()}°';
  final why = row.firedBecause.isEmpty ? '' : ' · ${row.firedBecause}';
  final file = row.fileDirect.isEmpty ? '' : ' · file_direct ${row.fileDirect} · gps_heading $gps$why';
  final note = row.note.isEmpty ? '' : ' · ${row.note}';
  return '$when · ${row.name} · ${passTypeEn(row.typeLabel)} · $limit · ${row.aheadM}m ahead · $calls$file$note';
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
    String check = 'unsure',
    String tripId = '',
    String fileDirect = '',
    double? gpsHeading,
    String firedBecause = '',
    String note = '',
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
          check: check,
          tripId: tripId.isEmpty ? rideId : tripId,
          fileDirect: fileDirect,
          gpsHeading: gpsHeading,
          firedBecause: firedBecause,
          note: note,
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

  Future<void> setCheck(PassEntry row, String check) async {
    final i = entries.indexWhere((e) => e.rideId == row.rideId && e.cameraId == row.cameraId && e.atMs == row.atMs);
    if (i < 0) return;
    entries[i] = entries[i].copyWith(check: check, note: _wrongWayNote(entries[i], check));
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(entries.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }
}

bool _wrongWay(PassEntry row) {
  if (row.firedBecause == 'bidirectional') return false;
  if (row.gpsHeading == null) return false;
  final file = Camera.headingToDeg(row.fileDirect);
  if (file == null) return false;
  return smallestAngle(row.gpsHeading!, (file + 180) % 360) <= 45;
}

String _wrongWayNote(PassEntry row, String check) {
  if (check == 'missed' && _wrongWay(row)) return '反向';
  return '';
}
