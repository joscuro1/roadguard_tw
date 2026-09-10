import 'package:flutter_tts/flutter_tts.dart';

class VoiceAlerts {
  VoiceAlerts();

  final FlutterTts _tts = FlutterTts();
  bool _ready = false;

  Future<void> warm() async {
    if (_ready) return;
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.52);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(false);
      _ready = true;
    } catch (_) {}
  }

  Future<void> speak(String text, double volume) async {
    await warm();
    try {
      await _tts.stop();
      await _tts.setVolume(volume.clamp(0, 1));
      await _tts.setLanguage('en-US');
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> silence() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
