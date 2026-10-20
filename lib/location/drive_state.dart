import 'package:flutter/foundation.dart';

import '../models/camera.dart';

enum DrivePhase { idle, starting, live }

class DriveState extends ChangeNotifier {
  DrivePhase phase = DrivePhase.idle;
  int speedKmh = 0;
  int gpsBars = 0;
  int? limitKph;
  int? roadLimitKmh;
  int? distanceM;
  Camera? camera;
  bool lowConfidence = false;
  bool overLimit = false;
  int pulseToken = 0;
  int cameraCount = 0;
  String? error;
  int? lastFixAt;
  double? lat;
  double? lng;

  void setPhase(DrivePhase next, {String? error, bool clearError = false}) {
    phase = next;
    if (clearError) {
      this.error = null;
    } else if (error != null) {
      this.error = error;
    }
    notifyListeners();
  }

  void setCameraCount(int n) {
    cameraCount = n;
    notifyListeners();
  }

  void applyFix({
    required int speedKmh,
    required int gpsBars,
    required int? limitKph,
    required int? roadLimitKmh,
    required int? distanceM,
    required Camera? camera,
    required bool lowConfidence,
    required bool overLimit,
    required bool pulseOver,
    required int timestamp,
    required double lat,
    required double lng,
  }) {
    this.speedKmh = speedKmh;
    this.gpsBars = gpsBars;
    this.limitKph = limitKph;
    this.roadLimitKmh = roadLimitKmh;
    this.distanceM = distanceM;
    this.camera = camera;
    this.lowConfidence = lowConfidence;
    this.overLimit = overLimit;
    if (pulseOver) pulseToken++;
    lastFixAt = timestamp;
    this.lat = lat;
    this.lng = lng;
    error = null;
    notifyListeners();
  }
}
