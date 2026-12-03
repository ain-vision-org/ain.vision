import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../l10n/app_localizations.dart';
import '../reminders/egyptian_reminder_parser.dart';
import '../reminders/reminder_service.dart';
import '../theme/ain_theme.dart';
import '../widgets/big_button.dart';

/// Push-to-talk local reminder commands. No recording before a user tap.
/// If the on-device Android recognizer is unavailable, typed commands work.
class TalkScreen extends StatefulWidget {
  const TalkScreen({super.key, required this.onClose, this.reminders});

  final VoidCallback onClose;
  final ReminderService? reminders;

  @override
  State<TalkScreen> createState() => _TalkScreenState();
}

class _TalkScreenState extends State<TalkScreen> {
  final _speech = stt.SpeechToText();
  final _text = TextEditingController();
  ParsedReminder? _pending;
  String _message = '';
  bool _listening = false;
  bool _busy = false;

  @override
  void dispose() {
    _speech.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    if (_busy || _listening) return;
    final s = AppStrings.of(context);
    try {
      final ready = await _speech.initialize(
        options: [stt.SpeechToText.androidNoBluetooth],
        onError: (_) {
          if (mounted) {
            setState(() {
              _listening = false;
              _message = s.voiceUnavailable;
            });
          }
        },
        onStatus: (status) {
          if (mounted && status == stt.SpeechToText.doneStatus) {
            setState(() => _listening = false);
          }
        },
      );
      if (!mounted) return;
      if (!ready) {
        setState(() => _message = s.voiceLanguageMissing);
        return;
      }
      await widget.reminders?.speaker.stop();
      setState(() { _listening = true; _message = s.voiceListening; });
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: 'ar_EG',
          onDevice: true,
          partialResults: false,
          listenMode: stt.ListenMode.confirmation,
          listenFor: const Duration(seconds: 12),
        ),
        onResult: (result) {
          if (!mounted) return;
          _text.text = result.recognizedWords;
          if (result.finalResult) {
            setState(() => _listening = false);
            _prepare();
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _listening = false;
          _message = s.voiceRecognizerUnavailable;
        });
      }
    }
  }

  void _prepare() {
    final s = AppStrings.of(context);
    final command = EgyptianReminderParser.parse(_text.text);
    setState(() {
      _pending = command;
      _message = command?.confirmation(s) ?? s.voiceInvalid;
    });
    if (command != null) {
      widget.reminders?.speaker.stop();
      widget.reminders?.speaker.say(command.confirmation(s));
    }
  }

  Future<void> _confirm() async {
    final parsed = _pending;
    final service = widget.reminders;
    final s = AppStrings.of(context);
    if (parsed == null || service == null || _busy) return;
    setState(() => _busy = true);
    try {
      final permissions = await service.add(
        name: parsed.name,
        hour: parsed.hour,
        minute: parsed.minute,
        repeat: parsed.repeat,
      );
      if (!mounted) return;
      final message = !permissions.notifications || !permissions.exactAlarms
          ? s.voiceMissingPermissions
          : s.voiceSaved;
      setState(() { _pending = null; _busy = false; _message = message; _text.clear(); });
      await service.speaker.stop();
      await service.speaker.say(message);
    } catch (_) {
      if (mounted) {
        setState(() { _busy = false; _message = s.voiceSaveFailed; });
      }
    }
  }

  Future<void> _close() async {
    await _speech.cancel();
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (widget.reminders == null) {
      return Padding(
        padding: const EdgeInsets.all(AinSizes.gap),
        child: Column(
          children: [
            Expanded(child: Center(child: Text(s.talkNotReady, key: const Key('talk-word')))),
            BigButton(key: const Key('talk-close'), label: s.closeButton, primary: true, onPressed: _close),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(AinSizes.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: Center(child: Semantics(
            liveRegion: true,
            child: Text(_message.isEmpty ? s.voicePrompt : _message, key: const Key('talk-word'),
              textAlign: TextAlign.center, style: AinText.body.copyWith(color: AinColors.text)),
          ))),
          TextField(
            key: const Key('talk-input'),
            controller: _text,
            style: AinText.body.copyWith(color: AinColors.text),
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => _pending = null),
            onSubmitted: (_) => _prepare(),
            decoration: InputDecoration(labelText: s.voiceInputLabel),
          ),
          const SizedBox(height: AinSizes.gap),
          if (_pending == null) ...[
            BigButton(key: const Key('talk-mic'), label: _listening ? s.voiceListening : s.voiceMicButton,
              icon: Icons.mic_rounded, primary: true, onPressed: _listening || _busy ? null : _listen),
            const SizedBox(height: AinSizes.gap),
            BigButton(key: const Key('talk-parse'), label: s.voiceParseButton, onPressed: _busy ? null : _prepare),
          ] else ...[
            BigButton(key: const Key('talk-confirm'), label: s.voiceConfirmButton,
              primary: true, onPressed: _busy ? null : _confirm),
            const SizedBox(height: AinSizes.gap),
            BigButton(key: const Key('talk-cancel'), label: s.voiceCancelButton,
              onPressed: () => setState(() { _pending = null; _message = s.voiceCanceled; })),
          ],
          const SizedBox(height: AinSizes.gap),
          BigButton(key: const Key('talk-close'), label: s.closeButton, onPressed: _close),
        ],
      ),
    );
  }
}
