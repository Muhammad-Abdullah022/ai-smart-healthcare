import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'voice_service.dart' show sharedSpeech;

/// "Hey Health": hands-free start of the voice assistant, like "Hey Siri".
///
/// While the setting is on, the app is open and the home screen is on top, the phone listens with its own
/// speech recogniser for the wake phrase ("Hey Health", "Hi Health", "OK Health", "ہیلو ہیلتھ"). When it
/// hears it, the voice assistant opens and listens for the question.
///
/// Limits (said in Settings): works only while the app is open on the screen (not in the background or
/// with the screen off), uses the phone's speech service (internet may be needed), and uses more battery.
/// On Android the recogniser's start beep is silenced while it waits for the wake phrase.
class WakeWord with WidgetsBindingObserver {
  WakeWord._();
  static final WakeWord instance = WakeWord._();

  static const _key = 'wake_word_on';
  static const _beep = MethodChannel('app/wake_beep');

  /// "hey health", "hi helth", "ok health", "hello healthy" and the Urdu spelling.
  static final _phrase = RegExp(r'\b(hey|hay|hi|hai|hello|ok|okay)[\s,]+(health|helth|healthy|hel?th)\b|ہیلو\s*ہیلتھ|ہے\s*ہیلتھ');

  final SpeechToText _speech = sharedSpeech;

  /// The setting (saved on the phone).
  final ValueNotifier<bool> enabled = ValueNotifier(false);

  /// True while waiting for "Hey Health" (the home screen shows a small "listening" sign).
  final ValueNotifier<bool> waiting = ValueNotifier(false);

  bool _loaded = false;
  bool _foreground = true;
  bool _busy = false; // starting / stopping the recogniser
  bool _firing = false;
  Timer? _loop;
  Future<void> Function()? _onWake;
  bool Function()? _canListen;

  static bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = supported && (prefs.getBool(_key) ?? false);
    } catch (_) {}
    WidgetsBinding.instance.addObserver(this);
  }

  /// Turn on/off from Settings. Asks for the microphone permission. Returns false if it cannot work.
  Future<bool> setEnabled(bool on) async {
    await load();
    if (on) {
      if (!supported) return false;
      final ok = await _init();
      if (!ok) return false;
    } else {
      await _stop();
    }
    enabled.value = on;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, on);
    } catch (_) {}
    return true;
  }

  /// The home screen calls this: [onWake] opens the voice assistant (and returns when it closes);
  /// [canListen] says whether the home screen is visible (no other page or sheet on top).
  void attach({required Future<void> Function() onWake, required bool Function() canListen}) {
    _onWake = onWake;
    _canListen = canListen;
    _loop ??= Timer.periodic(const Duration(milliseconds: 900), (_) => _tick());
  }

  void detach() {
    _loop?.cancel();
    _loop = null;
    _onWake = null;
    _canListen = null;
    _stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) _stop();
  }

  Future<bool> _init() async {
    try {
      return await _speech.initialize();
    } catch (_) {
      return false;
    }
  }

  bool get _shouldListen =>
      enabled.value && _foreground && !_firing && _onWake != null && (_canListen?.call() ?? false);

  Future<void> _tick() async {
    if (_busy) return;
    if (!_shouldListen) {
      if (waiting.value) await _stop();
      return;
    }
    if (_speech.isListening) return;
    // The recogniser stops by itself after a silence: start it again.
    _busy = true;
    try {
      if (!await _init()) {
        enabled.value = false; // microphone permission removed
        return;
      }
      await _mute(true);
      await _speech.listen(
        localeId: 'en_US',
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 20),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true),
        onResult: _heard,
      );
      waiting.value = true;
    } catch (_) {
      waiting.value = false;
    } finally {
      _busy = false;
    }
  }

  void _heard(SpeechRecognitionResult r) {
    if (_firing || !waiting.value) return;
    if (_phrase.hasMatch(r.recognizedWords.toLowerCase())) _fire();
  }

  Future<void> _fire() async {
    _firing = true;
    await _stop();
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 300)); // let the recogniser finish stopping
    try {
      await _onWake?.call();
    } finally {
      // Give the recogniser a moment before listening for "Hey Health" again.
      await Future<void>.delayed(const Duration(milliseconds: 800));
      _firing = false;
    }
  }

  Future<void> _stop() async {
    waiting.value = false;
    try {
      if (_speech.isListening) await _speech.stop();
    } catch (_) {}
    await _mute(false);
  }

  /// Android only: silence the recogniser's start beep while waiting (the sound comes back when it stops).
  Future<void> _mute(bool on) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _beep.invokeMethod('mute', on);
    } catch (_) {}
  }
}
