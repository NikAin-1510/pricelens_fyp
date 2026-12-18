import 'package:flutter_tts/flutter_tts.dart';

/// Reads converted prices aloud, for users who find small text hard to read.
class SpeechService {
  FlutterTts? _tts;

  /// Sentence spoken for a conversion, e.g.
  /// "45,000 Indonesian Rupiah is about 10 ringgit 19 sen".
  static String phrase({required String amount, required String currencyName, required double myr}) {
    final sen = (myr * 100).round();
    final ringgit = sen ~/ 100, cents = sen % 100;
    final rm = [if (ringgit > 0 || cents == 0) '$ringgit ringgit', if (cents > 0) '$cents sen'].join(' ');
    return '$amount $currencyName is about $rm';
  }

  Future<void> speak(String text) async {
    try {
      final tts = _tts ??= FlutterTts();
      await tts.stop();
      await tts.setLanguage('en-US');
      await tts.setSpeechRate(0.45);
      await tts.speak(text);
    } catch (_) {
      // No text-to-speech engine on this device: nothing to read with.
    }
  }

  Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }
}
