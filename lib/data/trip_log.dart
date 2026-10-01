import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'geo.dart';

const tripStartKmh = 8;
const tripEndBelowMs = 3 * 60 * 1000;
const tripMinDistanceM = 300.0;
const tripMinDurationMs = 2 * 60 * 1000;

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
    this.open = false,
  });

  final String rideId;
  int startedAt;
  int endedAt;
  double distanceM;
  int maxKmh;
  double speedSum;
  int samples;
  bool open;

  int get avgKmh => samples == 0 ? 0 : (speedSum / samples).round();
  int get durationMs => endedAt > startedAt ? endedAt - startedAt : 0;

  Map<String, dynamic> toJson() => {
        'rideId': rideId,
        'startedAt': startedAt,
        'endedAt': endedAt,
        'distanceM': distanceM,
        'maxKmh': maxKmh,
        'speedSum': speedSum,
        'samples': samples,
        'open': open,
      };

  factory TripSummary.fromJson(Map<String, dynamic> json) => TripSummary(
        rideId: json['rideId'] as String? ?? '',
        startedAt: (json['startedAt'] as num?)?.toInt() ?? 0,
        endedAt: (json['endedAt'] as num?)?.toInt() ?? 0,
        distanceM: (json['distanceM'] as num?)?.toDouble() ?? 0,
        maxKmh: (json['maxKmh'] as num?)?.toInt() ?? 0,
        speedSum: (json['speedSum'] as num?)?.toDouble() ?? 0,
        samples: (json['samples'] as num?)?.toInt() ?? 0,
        open: json['open'] as bool? ?? false,
      );
}

class TripLog extends ChangeNotifier {
  static const _key = 'trip_log_v1';
  final List<TripSummary> trips = [];
  double? _lat;
  double? _lng;
  int _ts = 0;
  int? _belowSince;
  int? _lastProgressAt;
  double _armM = 0;
  int _savedAt = 0;
  bool _usedSessionId = false;

  String? get openRideId {
    for (final trip in trips) {
      if (trip.open) return trip.rideId;
    }
    return null;
  }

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
      final before = trips.length;
      for (final trip in trips) {
        trip.open = false;
      }
      trips.removeWhere((t) => t.distanceM < tripMinDistanceM || t.durationMs < tripMinDurationMs);
      notifyListeners();
      if (trips.length != before) unawaited(_save());
    } catch (_) {}
  }

  /// Starts after about 40 m at 8 km/h or faster.
  /// Leaving the app open does not keep the card growing: 3 minutes without
  /// movement ends it. The next real ride is a new card. 0 km trips are dropped.
  void noteMove({
    required String rideId,
    required int atMs,
    required double lat,
    required double lng,
    required int speedKmh,
  }) {
    final step = _stepM(atMs, lat, lng);
    final current = _open;
    if (current == null) {
      if (speedKmh >= tripStartKmh && step != null && step >= 1) {
        _armM += step;
        if (_armM >= 40) {
          final id = _usedSessionId ? atMs.toString() : rideId;
          _usedSessionId = true;
          final trip = _start(id, atMs);
          _commit(trip, atMs, _armM, speedKmh);
          _lastProgressAt = atMs;
          _belowSince = null;
          _armM = 0;
        }
      } else if (speedKmh < tripStartKmh) {
        _armM = 0;
      }
    } else if (speedKmh >= tripStartKmh && step != null && step >= 1) {
      _belowSince = null;
      _commit(current, atMs, step, speedKmh);
      _lastProgressAt = atMs;
    } else {
      _markIdle(current, atMs);
    }
    _lat = lat;
    _lng = lng;
    _ts = atMs;
    _maybeSave(atMs);
  }

  /// Wall clock, so a parked phone still ends the ride after 3 minutes.
  void tick(int atMs) {
    final current = _open;
    if (current == null) return;
    final last = _lastProgressAt ?? current.startedAt;
    if (atMs - last < tripEndBelowMs) return;
    _close(current, atMs);
    _maybeSave(atMs, force: true);
  }

  TripSummary? get _open {
    for (final trip in trips) {
      if (trip.open) return trip;
    }
    return null;
  }

  TripSummary _start(String id, int atMs) {
    final trip = TripSummary(rideId: id, startedAt: atMs, endedAt: atMs, open: true);
    trips.insert(0, trip);
    if (trips.length > 30) trips.removeRange(30, trips.length);
    return trip;
  }

  void _markIdle(TripSummary trip, int atMs) {
    _belowSince ??= atMs;
    if (atMs > trip.endedAt) trip.endedAt = atMs;
    final last = _lastProgressAt ?? trip.startedAt;
    final stopped = atMs - _belowSince! >= tripEndBelowMs;
    final stuck = atMs - last >= tripEndBelowMs;
    if (stopped || stuck) _close(trip, atMs);
  }

  double? _stepM(int atMs, double lat, double lng) {
    if (_lat == null || _lng == null || _ts <= 0 || atMs <= _ts) return null;
    final dt = (atMs - _ts) / 1000.0;
    if (dt <= 0 || dt > 15) return null;
    final moved = haversineM(_lat!, _lng!, lat, lng);
    if (moved >= 150) return null;
    final pace = moved / dt * 3.6;
    if (pace >= gpsJumpKmh) return null;
    return moved;
  }

  void _commit(TripSummary trip, int atMs, double moved, int speedKmh) {
    if (atMs < trip.startedAt) trip.startedAt = atMs;
    if (atMs > trip.endedAt) trip.endedAt = atMs;
    trip.distanceM += moved;
    trip.speedSum += speedKmh;
    trip.samples += 1;
    if (speedKmh > trip.maxKmh) trip.maxKmh = speedKmh;
  }

  void _close(TripSummary trip, int atMs) {
    trip.open = false;
    trip.endedAt = atMs;
    _belowSince = null;
    _lastProgressAt = null;
    _armM = 0;
    final keep = trip.distanceM >= tripMinDistanceM && trip.durationMs >= tripMinDurationMs;
    if (!keep) trips.remove(trip);
  }

  void _maybeSave(int atMs, {bool force = false}) {
    if (!force && atMs - _savedAt < 5000) return;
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
