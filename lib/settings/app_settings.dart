import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const alertDistances = [300, 500, 800];
const graceOptions = [0, 5, 10];

enum VehicleMode { full, car, motorcycle, scooter }

enum ThemeChoice { system, light, dark }

enum HudStyle { gauge, numbers }

HudStyle parseHudStyle(String? raw) {
  return raw == 'numbers' ? HudStyle.numbers : HudStyle.gauge;
}

ThemeChoice parseThemeChoice(String? raw, bool? legacyLight) {
  switch (raw) {
    case 'system':
      return ThemeChoice.system;
    case 'light':
      return ThemeChoice.light;
    case 'dark':
      return ThemeChoice.dark;
    default:
      return (legacyLight ?? false) ? ThemeChoice.light : ThemeChoice.dark;
  }
}

const vehicleLabels = {
  VehicleMode.full: 'Full',
  VehicleMode.car: 'Car',
  VehicleMode.motorcycle: 'Motorcycle',
  VehicleMode.scooter: 'Scooter',
};

VehicleMode parseVehicleMode(String? raw) {
  return VehicleMode.values.where((m) => m.name == raw).firstOrNull ?? VehicleMode.full;
}

class AppSettings {
  const AppSettings({
    this.alertDistanceM = 500,
    this.voiceEnabled = true,
    this.voiceVolume = 0.85,
    this.graceKmh = 0,
    this.keepScreenOn = true,
    this.vehicleMode = VehicleMode.motorcycle,
    this.vehicleAsked = false,
    this.elevatedOnly = false,
    this.myDirectionOnly = true,
    this.floatingDisplay = false,
    this.backgroundMode = true,
    this.themeMode = ThemeChoice.dark,
    this.hudStyle = HudStyle.gauge,
    this.powerSaver = false,
  });

  final int alertDistanceM;
  final bool voiceEnabled;
  final double voiceVolume;
  final int graceKmh;
  final bool keepScreenOn;
  final VehicleMode vehicleMode;
  /// False until the first-launch question, or until a saved mode exists.
  final bool vehicleAsked;
  final bool elevatedOnly;
  final bool myDirectionOnly;
  final bool floatingDisplay;
  final bool backgroundMode;
  final ThemeChoice themeMode;
  /// Gauge is the dial. Numbers is the big-speed HUD.
  final HudStyle hudStyle;
  /// Slower GPS after a trip. Off by default. Never cuts GPS during a ride.
  final bool powerSaver;

  AppSettings copyWith({
    int? alertDistanceM,
    bool? voiceEnabled,
    double? voiceVolume,
    int? graceKmh,
    bool? keepScreenOn,
    VehicleMode? vehicleMode,
    bool? vehicleAsked,
    bool? elevatedOnly,
    bool? myDirectionOnly,
    bool? floatingDisplay,
    bool? backgroundMode,
    ThemeChoice? themeMode,
    HudStyle? hudStyle,
    bool? powerSaver,
  }) {
    return AppSettings(
      alertDistanceM: alertDistanceM ?? this.alertDistanceM,
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      voiceVolume: voiceVolume ?? this.voiceVolume,
      graceKmh: graceKmh ?? this.graceKmh,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      vehicleMode: vehicleMode ?? this.vehicleMode,
      vehicleAsked: vehicleAsked ?? this.vehicleAsked,
      elevatedOnly: elevatedOnly ?? this.elevatedOnly,
      myDirectionOnly: myDirectionOnly ?? this.myDirectionOnly,
      floatingDisplay: floatingDisplay ?? this.floatingDisplay,
      backgroundMode: backgroundMode ?? this.backgroundMode,
      themeMode: themeMode ?? this.themeMode,
      hudStyle: hudStyle ?? this.hudStyle,
      powerSaver: powerSaver ?? this.powerSaver,
    );
  }

  Map<String, dynamic> toJson() => {
        'alertDistanceM': alertDistanceM,
        'voiceEnabled': voiceEnabled,
        'voiceVolume': voiceVolume,
        'graceKmh': graceKmh,
        'keepScreenOn': keepScreenOn,
        'vehicleMode': vehicleMode.name,
        'vehicleAsked': vehicleAsked,
        'elevatedOnly': elevatedOnly,
        'myDirectionOnly': myDirectionOnly,
        'floatingDisplay': floatingDisplay,
        'backgroundMode': backgroundMode,
        'themeMode': themeMode.name,
        'hudStyle': hudStyle.name,
        'powerSaver': powerSaver,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final dist = json['alertDistanceM'];
    final grace = json['graceKmh'];
    final savedMode = json['vehicleMode'] as String?;
    return AppSettings(
      alertDistanceM: alertDistances.contains(dist) ? dist as int : 500,
      voiceEnabled: json['voiceEnabled'] as bool? ?? true,
      voiceVolume: ((json['voiceVolume'] as num?)?.toDouble() ?? 0.85).clamp(0, 1),
      graceKmh: graceOptions.contains(grace) ? grace as int : 0,
      keepScreenOn: json['keepScreenOn'] as bool? ?? true,
      vehicleMode: savedMode == null ? VehicleMode.motorcycle : parseVehicleMode(savedMode),
      vehicleAsked: json['vehicleAsked'] as bool? ?? savedMode != null,
      elevatedOnly: json['elevatedOnly'] as bool? ?? false,
      myDirectionOnly: json['myDirectionOnly'] as bool? ?? true,
      floatingDisplay: json['floatingDisplay'] as bool? ?? false,
      backgroundMode: json['backgroundMode'] as bool? ?? true,
      themeMode: parseThemeChoice(json['themeMode'] as String?, json['lightMode'] as bool?),
      hudStyle: parseHudStyle(json['hudStyle'] as String?),
      powerSaver: json['powerSaver'] as bool? ?? false,
    );
  }
}

class SettingsStore extends ChangeNotifier {
  SettingsStore();

  static const _key = 'rg.tw.settings';
  AppSettings _value = const AppSettings();
  bool _ready = false;

  AppSettings get value => _value;
  bool get ready => _ready;

  Future<void> hydrate() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        _value = AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }
    _ready = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_value.toJson()));
  }

  Future<void> setAlertDistance(int v) async {
    _value = _value.copyWith(alertDistanceM: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setVoiceEnabled(bool v) async {
    _value = _value.copyWith(voiceEnabled: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setVoiceVolume(double v) async {
    _value = _value.copyWith(voiceVolume: v.clamp(0, 1));
    notifyListeners();
    await _persist();
  }

  Future<void> setGrace(int v) async {
    _value = _value.copyWith(graceKmh: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setKeepScreenOn(bool v) async {
    _value = _value.copyWith(keepScreenOn: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setVehicleMode(VehicleMode v) async {
    _value = _value.copyWith(vehicleMode: v, vehicleAsked: true);
    notifyListeners();
    await _persist();
  }

  Future<void> setElevatedOnly(bool v) async {
    _value = _value.copyWith(elevatedOnly: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setMyDirectionOnly(bool v) async {
    _value = _value.copyWith(myDirectionOnly: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setFloatingDisplay(bool v) async {
    _value = _value.copyWith(floatingDisplay: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setBackgroundMode(bool v) async {
    _value = _value.copyWith(backgroundMode: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setThemeMode(ThemeChoice v) async {
    _value = _value.copyWith(themeMode: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setHudStyle(HudStyle v) async {
    _value = _value.copyWith(hudStyle: v);
    notifyListeners();
    await _persist();
  }

  Future<void> setPowerSaver(bool v) async {
    _value = _value.copyWith(powerSaver: v);
    notifyListeners();
    await _persist();
  }
}
