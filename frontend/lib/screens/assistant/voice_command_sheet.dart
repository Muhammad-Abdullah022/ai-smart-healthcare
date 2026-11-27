import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/i18n/lang.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/assistant_repository.dart';
import '../../services/voice_service.dart';
import '../../widgets/motion.dart';

/// "Bol kar poochiye": tap the mic, ask in Urdu / Roman Urdu / English, hear the answer.
/// Examples: "meri dawai kab hai?", "آج کی دوائیں", "mera BP kitna tha", "blood donors kholo".
Future<void> showVoiceCommandSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _VoiceSheet(),
    );

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet();

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> {
  late final ApiClient _api = context.read<AuthProvider>().repository.api;
  late final VoiceService _voice = VoiceService()
    ..urduAudio = (text, lang) => _api.postForBytes('/voice/tts', {'text': text, 'language': lang});
  String _lang = Lang.instance.urdu ? 'ur' : 'roman_ur';
  String _heard = '';
  String? _reply;
  String? _route;
  bool _listening = false;
  bool _thinking = false;
  final _typed = TextEditingController();

  static const _examples = {
    'ur': ['میری دوا کب ہے؟', 'آج کی دوائیں', 'میرا بی پی کتنا تھا', 'بچے کا اگلا ٹیکہ'],
    'roman_ur': ['Meri dawai kab hai?', 'Aaj ki dawaiyan', 'Mera BP kitna tha', 'Blood donors kholo'],
    'en': ['When is my next medicine?', 'Today medicines', 'My last blood pressure', 'Open reports'],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _listen());
  }

  @override
  void dispose() {
    _voice.stopListening();
    _voice.stopSpeaking();
    _typed.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    await _voice.stopSpeaking();
    setState(() {
      _listening = true;
      _heard = '';
      _reply = null;
      _route = null;
    });
    final locale = _lang == 'en' ? 'en_US' : 'ur_PK';
    final ok = await _voice.listen(locale, (words, isFinal) {
      if (!mounted) return;
      setState(() => _heard = words);
      if (isFinal) _ask(words);
    }, onDone: () {
      if (mounted) setState(() => _listening = false);
    });
    if (!ok && mounted) {
      setState(() {
        _listening = false;
        _reply = _lang == 'en'
            ? 'The microphone is not available here. Type your question below.'
            : 'یہاں مائیکروفون دستیاب نہیں۔ نیچے اپنا سوال لکھیں۔';
      });
    }
  }

  Future<void> _ask(String text) async {
    if (text.trim().isEmpty) return;
    await _voice.stopListening();
    setState(() {
      _listening = false;
      _thinking = true;
      _heard = text;
    });
    String reply;
    String? route;
    try {
      final r = await _api.post('/assistant/voice-command', body: {
        'text': text,
        'language': _lang,
        'tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      }) as Map<String, dynamic>;
      reply = r['reply'] as String? ?? '';
      route = r['route'] as String?;
      if (reply.isEmpty) {
        // Not an app command: ask the AI health assistant.
        final a = await AssistantRepository(_api).send(message: text, language: _lang);
        reply = a.message.text;
      }
    } on ApiException catch (e) {
      reply = e.message;
    }
    if (!mounted) return;
    setState(() {
      _thinking = false;
      _reply = reply;
      _route = route;
    });
    _voice.speak(reply, _lang);
  }

  @override
  Widget build(BuildContext context) {
    final examples = _examples[_lang]!;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ur', label: Text('اردو')),
              ButtonSegment(value: 'roman_ur', label: Text('Roman')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {_lang},
            onSelectionChanged: (s) => setState(() => _lang = s.first),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: _listening ? _voice.stopListening : _listen,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: _listening ? 108 : 92,
              height: _listening ? 108 : 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _listening ? AppColors.critical : AppColors.accent,
                boxShadow: [
                  BoxShadow(
                      color: (_listening ? AppColors.critical : AppColors.accent).withAlpha(90),
                      blurRadius: _listening ? 30 : 16,
                      spreadRadius: _listening ? 6 : 1),
                ],
              ),
              child: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded, color: Colors.white, size: 46),
            ),
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _listening
                ? WaveBars(key: const ValueKey('w'), color: AppColors.critical, bars: 9)
                : _thinking
                    ? TypingDots(key: const ValueKey('t'), color: AppColors.accent)
                    : const SizedBox(key: ValueKey('n'), height: 28),
          ),
          const SizedBox(height: 8),
          Text(
            _listening
                ? (_lang == 'en' ? 'Listening… speak now' : 'سن رہا ہوں… بولیں')
                : _thinking
                    ? (_lang == 'en' ? 'Thinking…' : 'سوچ رہا ہوں…')
                    : (_lang == 'en' ? 'Tap the mic and ask' : 'مائیک دبائیں اور پوچھیں'),
            style: TextStyle(color: AppColors.textMuted),
          ),
          if (_heard.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('“$_heard”',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.deep)),
          ],
          if (_reply != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.accentTint, borderRadius: BorderRadius.circular(16)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.volume_up_rounded, color: AppColors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(_reply!, style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.text)),
                ),
              ]),
            ),
            if (_route != null) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.accent, minimumSize: const Size.fromHeight(46)),
                onPressed: () {
                  final r = _route!;
                  final router = GoRouter.of(context);
                  Navigator.pop(context);
                  router.push(r);
                },
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(_lang == 'en' ? 'Open' : 'کھولیں'),
              ),
            ],
          ],
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final e in examples) ActionChip(label: Text(e), onPressed: () => _ask(e)),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _typed,
            textInputAction: TextInputAction.send,
            onSubmitted: (v) {
              _ask(v);
              _typed.clear();
            },
            decoration: InputDecoration(
              hintText: _lang == 'en' ? 'Or type your question' : 'یا اپنا سوال لکھیں',
              suffixIcon: IconButton(
                icon: const Icon(Icons.send_rounded),
                onPressed: () {
                  _ask(_typed.text);
                  _typed.clear();
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
