import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class OverlayBridge {
  OverlayBridge._();
  static const _ch = MethodChannel('tw.roadguard/overlay');

  static Future<bool> canDraw() async {
    try {
      return await _ch.invokeMethod<bool>('canDraw') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestPermission() async {
    try {
      await Permission.systemAlertWindow.request();
    } catch (_) {}
    try {
      await _ch.invokeMethod('requestPermission');
    } catch (_) {}
  }

  static Future<void> show() async {
    try {
      await _ch.invokeMethod('show');
    } catch (_) {}
  }

  static Future<void> hide() async {
    try {
      await _ch.invokeMethod('hide');
    } catch (_) {}
  }

  static Future<void> setFloating(bool v) async {
    try {
      await _ch.invokeMethod('setFloating', v);
    } catch (_) {}
  }

  static Future<void> moveToBack() async {
    try {
      await _ch.invokeMethod('moveToBack');
    } catch (_) {}
  }

  static Future<void> enterPip() async {
    try {
      await _ch.invokeMethod('enterPip');
    } catch (_) {}
  }

  static Future<void> shareText(String text) async {
    try {
      await _ch.invokeMethod('share', text);
    } catch (_) {}
  }

  static Future<void> update({
    required int speed,
    int? limit,
    int? dist,
    required bool over,
  }) async {
    try {
      await _ch.invokeMethod('update', {
        'speed': speed,
        'limit': limit,
        'dist': dist,
        'over': over,
      });
    } catch (_) {}
  }

  static Future<bool> enable() async {
    await setFloating(true);
    if (!await canDraw()) {
      await requestPermission();
    }
    if (await canDraw()) {
      await show();
      await moveToBack();
      return true;
    }
    await enterPip();
    return false;
  }

  static Future<void> disable() async {
    await setFloating(false);
    await hide();
  }

  static Future<void> forceClose() async {
    try {
      await setFloating(false);
      await hide();
      await _ch.invokeMethod('forceClose');
    } catch (_) {}
  }

  static void bind({required void Function() onDismissed}) {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'overlayDismissed') onDismissed();
    });
  }
}
