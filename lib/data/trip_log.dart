import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'geo.dart';

/// Parked summary for one ride. Points are not stored.
class TripSummary {
  TripSummary({
    required this.rideId,
    required this.startedAt,
    required this.endedAt,
    this.distanceM = 0,
    this.maxKmh = 0,
    this.speedSum = 0,
    this.samples = 0,
  });

  final String rideId;
  int startedAt;
  int endedAt;
  double distanceM;
  int maxKmh;
  double speedSum;
  int samples;

  int get avgKmh => samples == 0 ? 0 : (speedSum / samples).round();

  Map<String, dynamic> toJson() => {
        'rideId': rideId,
        'startedAt': startedAt,
        'endedAt': endedAt,
        'distanceM': distanceM,
        'maxKmh': maxKmh,
        'speedSum': speedSum,
        'samples': samples,
      };

  factory TripSummary.fromJson(Map<String, dynamic> json) => TripSummary(
        rideId: json['rideId'] as String? ?? '',
        startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
        endedAt: (json['endedAt'] as num?)?.toInt() ?? 0,
        distanceM: (json['distanceM'] as num?)?.toDouble() ?? 0,
        maxKmh: (json['maxKmh'] as num?)?.toInt() ?? 0,
        speedSum: (json['speedSum'] as num?)?.toDouble() ?? 0,
        samples: (json['samples'] as num?)?.toInt() ?? 0,
      );
}

class TripLog extends ChangeNotifier {
  static const _key = 'trip_log_v1';
  final List<TripSummary> trips = [];
  double? _lat;
  double? _lng;
  int _ts = 0;
  int _savedAt = 0;

  TripSummary? find(String rideId) {
    for (final trip in trips) {
      if (trip.rideId == rideId) return trip;
    }
    return null;
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      trips
        ..clear()
        ..addAll(list.whereType<Map>().map((e) => TripSummary.fromJson(Map<String, dynamic>.from(e))));
      notifyListeners();
    } catch (_) {}
  }

  /// Adds distance and speed only. The path itself is discarded.
  void noteMove({
    required String rideId,
    required int atMs,
    required double lat,
    required double lng,
    required int speedKmh,
  }) {
    var trip = find(rideId);
    if (trip == null) {
      trip = TripSummary(rideId: rideId, startedAt: atMs, endedAt: atMs);
      trips.insert(0, trip);
      if (trips.length > 30) trips.removeRange(30, trips.length);
    }
    if (trip.startedAt == 0 || atMs < trip.startedAt) trip.startedAt = atMs;
    if (atMs > trip.endedAt) trip.endedAt = atMs;

    if (_lat != null && _lng != null && _ts > 0 && atMs > _ts) {
      final dt = (atMs - _ts) / 1000.0;
      final moved = haversineM(_lat!, _lng!, lat, lng);
      final pace = dt > 0 ? moved / dt * 3.6 : 999.0;
      if (dt > 0 && dt <= 15 && moved < 150 && pace < gpsJumpKmh && speedKmh >= 8) {
        trip.distanceM += moved;
        trip.speedSum += speedKmh;
        trip.samples += 1;
        if (speedKmh > trip.maxKmh) trip.maxKmh = speedKmh;
      }
    }
    _lat = lat;
    _lng = lng;
    _ts = atMs;
    if (atMs - _savedAt < 5000) return;
    _savedAt = atMs;
    notifyListeners();
    _save();
  }

  Future<void> flush() async {
    _savedAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(trips.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }
}
