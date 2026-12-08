import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

abstract class VoiceEngine {
  Future<bool> startListening({
    required void Function(String recognizedText, bool isFinal) onResult,
    required void Function(String message) onError,
    required VoidCallback onDone,
  });

  Future<void> stopListening();

  Future<void> speak(String text, {VoidCallback? onComplete});

  Future<void> stopSpeaking();
}

class DeviceVoiceService implements VoiceEngine {
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _speechInitialized = false;
  bool _ttsInitialized = false;
  String? _turkishLocaleId;

  void Function(String message)? _activeOnError;
  VoidCallback? _activeOnDone;

  Future<bool> _ensureSpeechReady() async {
    if (_speechInitialized) return true;
    try {
      final available = await _speech.initialize(
        onError: (err) {
          _activeOnError?.call(_friendlySpeechError(err.errorMsg));
        },
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _activeOnDone?.call();
          }
        },
      );
      if (!available) return false;

      try {
        final locales = await _speech.locales();
        for (final loc in locales) {
          final id = loc.localeId.toLowerCase();
          if (id == 'tr_tr' || id == 'tr-tr' || id.startsWith('tr')) {
            _turkishLocaleId = loc.localeId;
            break;
          }
        }
      } catch (_) {
        _turkishLocaleId = 'tr_TR';
      }

      _speechInitialized = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  String _friendlySpeechError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('permission')) {
      return 'Mikrofon izni gerekiyor. Telefon ayarlarından mikrofon izni verin.';
    }
    if (lower.contains('no_match') || lower.contains('speech_timeout')) {
      return 'Ses duyulamadı. Mikrofona yakın ve anlaşılır tekrar söyleyin.';
    }
    if (lower.contains('network')) {
      return 'Ses tanıma için bağlantı sorunu oluştu. İsterseniz Elle Yaz ile kaydedebilirsiniz.';
    }
    return 'Ses alınamadı, tekrar deneyebilirsiniz.';
  }

  @override
  Future<bool> startListening({
    required void Function(String recognizedText, bool isFinal) onResult,
    required void Function(String message) onError,
    required VoidCallback onDone,
  }) async {
    await stopSpeaking();
    _activeOnError = onError;
    _activeOnDone = onDone;

    final ready = await _ensureSpeechReady();
    if (!ready) {
      onError(
        'Bu telefonda sesli giriş başlatılamadı. Mikrofon iznini kontrol edin veya Elle Yaz kullanın.',
      );
      return false;
    }

    try {
      await _speech.listen(
        localeId: _turkishLocaleId ?? 'tr_TR',
        listenFor: const Duration(seconds: 35),
        pauseFor: const Duration(seconds: 4),
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: false,
        ),
        onResult: (result) {
          onResult(result.recognizedWords, result.finalResult);
        },
      );
      return true;
    } catch (_) {
      // Retry once with device default locale if tr_TR threw on vendor ROM
      try {
        await _speech.listen(
          listenFor: const Duration(seconds: 35),
          pauseFor: const Duration(seconds: 4),
          listenOptions: SpeechListenOptions(
            partialResults: true,
            cancelOnError: false,
          ),
          onResult: (result) {
            onResult(result.recognizedWords, result.finalResult);
          },
        );
        return true;
      } catch (_) {
        onError('Ses tanıma başlatılamadı. Elle Yaz ile kaydedebilirsiniz.');
        return false;
      }
    }
  }

  @override
  Future<void> stopListening() async {
    _activeOnError = null;
    _activeOnDone = null;
    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (_) {
      // Ignore stop errors if recognizer already closed
    }
  }

  Future<void> _ensureTtsReady() async {
    if (_ttsInitialized) return;
    await _tts.setLanguage('tr-TR');
    await _tts.setSpeechRate(0.46);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
    _ttsInitialized = true;
  }

  @override
  Future<void> speak(String text, {VoidCallback? onComplete}) async {
    if (text.trim().isEmpty) return;
    try {
      await _ensureTtsReady();
      _tts.setCompletionHandler(() {
        onComplete?.call();
      });
      _tts.setCancelHandler(() {
        onComplete?.call();
      });
      _tts.setErrorHandler((_) {
        onComplete?.call();
      });
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      onComplete?.call();
    }
  }

  @override
  Future<void> stopSpeaking() async {
    if (_ttsInitialized) {
      try {
        await _tts.stop();
      } catch (_) {
        // Ignore TTS stop errors
      }
    }
  }
}
