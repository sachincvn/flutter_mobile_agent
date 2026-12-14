import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../copilot.dart';

/// The phone's own speech recognition and voice: the fallback when a live call
/// cannot open.
class PhoneSpeech {
  final _stt = SpeechToText();
  final _tts = FlutterTts();
  bool _ready = false;
  late String _locale = MusoCopilot.speechLocale;

  /// Prepares both engines; false when recognition is unavailable or not allowed.
  Future<bool> prepare({required void Function(String status) onStatus, required void Function(String error) onError}) async {
    if (_ready) return true;
    _ready = await _stt.initialize(onStatus: onStatus, onError: (e) => onError(e.errorMsg));
    if (!_ready) return false;
    final locales = await _stt.locales();
    if (!locales.any((l) => l.localeId == _locale)) _locale = (await _stt.systemLocale())?.localeId ?? _locale;
    await _tts.setLanguage(MusoCopilot.speechLocale.replaceAll('_', '-'));
    await _tts.setSpeechRate(0.5);
    await _tts.awaitSpeakCompletion(true);
    return true;
  }

  Future<void> listen(void Function(String words, bool done) onResult) => _stt.listen(
        onResult: (r) => onResult(r.recognizedWords, r.finalResult),
        listenOptions: SpeechListenOptions(
          localeId: _locale,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
        ),
      );

  /// Stops listening; the last words still arrive through the result callback.
  Future<void> stopListening() async {
    if (_ready) await _stt.stop();
  }

  Future<void> cancelListening() async {
    if (_ready) await _stt.cancel();
  }

  Future<void> speak(String text) => _tts.speak(text);

  Future<void> stopSpeaking() => _tts.stop();
}
