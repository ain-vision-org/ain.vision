import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../reminders/egyptian_reminder_parser.dart';
import '../reminders/reminder.dart';
import '../reminders/reminder_phrases.dart';
import '../reminders/reminder_service.dart';
import '../reminders/voice_command_parser.dart';
import '../settings/app_settings.dart';
import '../speech/offline_speech.dart';
import '../theme/ain_theme.dart';
import '../widgets/big_button.dart';

typedef PendingReminderEdit = ({
  int id,
  String name,
  int hour,
  int minute,
  ReminderRepeat repeat,
});

/// Privacy-first local Egyptian command screen. Mic only starts after tapping.
/// Unknown phrases fail closed; editing/deleting always requires confirmation.
class TalkScreen extends StatefulWidget {
  const TalkScreen({
    super.key,
    required this.onClose,
    this.reminders,
    this.settings,
  });

  final VoidCallback onClose;
  final ReminderService? reminders;
  final AppSettings? settings;

  @override
  State<TalkScreen> createState() => _TalkScreenState();
}

class _TalkScreenState extends State<TalkScreen> with WidgetsBindingObserver {
  final _speech = OfflineSpeech();
  final _text = TextEditingController();

  ParsedReminder? _pending;
  PendingReminderEdit? _pendingEdit;
  int? _pendingDelete;
  String _message = '';
  String _lastSpoken = '';
  bool _listening = false;
  int _listenEpoch = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _speech.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_listening) return;
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _listenEpoch++;
      _speech.cancel();
      setState(() {
        _listening = false;
        _message = AppStrings.of(context).voicePrompt;
      });
    }
  }

  Future<void> _announce(String message) async {
    if (!mounted) return;
    setState(() { _message = message; _lastSpoken = message; });
    final speaker = widget.reminders?.speaker;
    await speaker?.stop();
    await speaker?.say(message);
  }

  Future<void> _listen() async {
    if (_busy || _listening) return;
    final s = AppStrings.of(context);
    final epoch = ++_listenEpoch;
    bool current() => mounted && _listenEpoch == epoch;
    setState(() {
      _listening = true;
      _message = s.voiceListening;
    });
    try {
      await widget.reminders?.speaker.stop();
      if (!current()) return;
      final text = await _speech.listen();
      if (!current()) return;
      setState(() => _listening = false);
      if (text == null) {
        setState(() => _message = s.voicePrompt);
        return;
      }
      _text.text = text;
      await _prepare();
    } on PlatformException catch (error) {
      if (!current()) return;
      setState(() => _message = switch (error.code) {
        'permission_denied' => s.voiceMicrophoneDenied,
        'no_match' => s.voiceNoMatch,
        _ => s.voiceLanguageMissing,
      });
    } catch (_) {
      if (current()) setState(() => _message = s.voiceRecognizerUnavailable);
    } finally {
      if (current() && _listening) setState(() => _listening = false);
    }
  }

  List<Reminder> _matching(String target) {
    final search = VoiceCommandParser.normalize(target);
    return [
      for (final r in widget.reminders?.reminders ?? <Reminder>[])
        if (r.enabled && VoiceCommandParser.normalize(r.name).contains(search)) r,
    ];
  }

  Future<void> _runCommand(VoiceCommand command) async {
    final s = AppStrings.of(context);
    final service = widget.reminders;
    if (service == null || _busy) return;
    switch (command.kind) {
      case VoiceCommandKind.time:
        final now = DateTime.now();
        await _announce(s.voiceCurrentTime(clockText(s, now.hour, now.minute)));
        return;
      case VoiceCommandKind.help:
        await _announce(s.voiceHelp);
        return;
      case VoiceCommandKind.today:
        final items = service.today();
        if (items.isEmpty) {
          await _announce(s.remindersEmpty);
        } else {
          final now = DateTime.now();
          final sentences = [
            s.voiceTodayTitle('${items.length}'),
            for (final item in items.take(4)) reminderSentence(s, item, now),
            if (items.length > 4) s.voiceTodayMany,
          ];
          await _announce(sentences.join(' '));
        }
        return;
      case VoiceCommandKind.repeat:
        final previous = _lastSpoken;
        if (previous.isEmpty) {
          await _announce(s.voiceNothingToRepeat);
        } else {
          await service.speaker.stop();
          await service.speaker.say(previous);
        }
        return;
      case VoiceCommandKind.slower:
      case VoiceCommandKind.faster:
        final settings = widget.settings;
        if (settings == null) {
          await _announce(s.voiceCannotChangeSpeed);
          return;
        }
        final previous = _lastSpoken;
        final faster = command.kind == VoiceCommandKind.faster;
        await settings.setSpeed(
          faster ? SpeechSpeed.faster : SpeechSpeed.slower,
          playSample: false,
        );
        if (!mounted) return;
        final feedback = faster ? s.voiceFasterSaved : s.voiceSlowerSaved;
        setState(() => _message = feedback);
        if (previous.isEmpty) _lastSpoken = feedback;
        await service.speaker.stop();
        await service.speaker.say(previous.isEmpty ? feedback : previous);
        return;
      case VoiceCommandKind.delete:
        final candidates = _matching(command.argument!);
        if (candidates.isEmpty) {
          await _announce(s.voiceNotFound(command.argument!));
        } else if (candidates.length != 1) {
          await _announce(s.voiceAmbiguous);
        } else {
          setState(() => _pendingDelete = candidates.single.id);
          await _announce(s.voiceDeleteConfirm(candidates.single.name));
        }
        return;
      case VoiceCommandKind.edit:
        final parsed = EgyptianReminderParser.parse('${s.voiceReminderPrefix} ${command.argument!}');
        if (parsed == null) {
          await _announce(s.voiceEditInvalid);
          return;
        }
        final candidates = _matching(parsed.name);
        if (candidates.isEmpty) {
          await _announce(s.voiceNotFound(parsed.name));
        } else if (candidates.length != 1) {
          await _announce(s.voiceAmbiguous);
        } else {
          final old = candidates.single;
          setState(() {
            _pendingEdit = (
              id: old.id,
              name: old.name,
              hour: parsed.hour,
              minute: parsed.minute,
              repeat: old.repeat,
            );
          });
          await _announce(s.voiceEditConfirm(
            old.name, clockText(s, parsed.hour, parsed.minute),
          ));
        }
        return;
    }
  }

  Future<void> _prepare() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    setState(() { _pending = null; _pendingDelete = null; _pendingEdit = null; });
    final command = VoiceCommandParser.parse(_text.text);
    if (command != null) {
      await _runCommand(command);
      return;
    }
    final parsed = EgyptianReminderParser.parse(_text.text);
    if (mounted) setState(() => _pending = parsed);
    await _announce(parsed?.confirmation(s) ?? s.voiceInvalid);
  }

  Future<void> _confirm() async {
    final service = widget.reminders;
    if (service == null || _busy) return;
    final s = AppStrings.of(context);
    final delete = _pendingDelete;
    final edit = _pendingEdit;
    final add = _pending;
    if (delete == null && edit == null && add == null) return;
    setState(() => _busy = true);
    try {
      if (delete != null) {
        await service.delete(delete);
        final feedback = s.reminderDeleted;
        // ReminderService.delete already announces this result.
        if (mounted) setState(() { _lastSpoken = feedback; _message = feedback; });
      } else if (edit != null) {
        await service.update(
          id: edit.id,
          name: edit.name,
          hour: edit.hour,
          minute: edit.minute,
          repeat: edit.repeat,
        );
        if (mounted) await _announce(s.voiceUpdated);
      } else if (add != null) {
        final permissions = await service.add(
          name: add.name,
          hour: add.hour,
          minute: add.minute,
          repeat: add.repeat,
        );
        final feedback = !permissions.notifications || !permissions.exactAlarms
            ? s.voiceMissingPermissions : s.voiceSaved;
        if (mounted) await _announce(feedback);
      }
      if (!mounted) return;
      setState(() {
        _pending = null;
        _pendingDelete = null;
        _pendingEdit = null;
        _text.clear();
      });
    } catch (_) {
      if (mounted) await _announce(s.voiceSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _cancel() {
    setState(() {
      _pending = null;
      _pendingDelete = null;
      _pendingEdit = null;
      _message = AppStrings.of(context).voiceCanceled;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (widget.reminders == null) {
      return Padding(
        padding: const EdgeInsets.all(AinSizes.gap),
        child: Column(children: [
          Expanded(child: Center(child: Text(s.talkNotReady, key: const Key('talk-word')))),
          BigButton(key: const Key('talk-close'), label: s.closeButton,
            primary: true, onPressed: widget.onClose),
        ]),
      );
    }
    final confirmation = _pending != null || _pendingEdit != null || _pendingDelete != null;
    return Padding(
      padding: const EdgeInsets.all(AinSizes.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: SingleChildScrollView(child: Semantics(
            liveRegion: true,
            child: Text(
              _message.isEmpty ? s.voicePrompt : _message,
              key: const Key('talk-word'),
              textAlign: TextAlign.center,
              style: AinText.body.copyWith(color: AinColors.text),
            ),
          ))),
          TextField(
            key: const Key('talk-input'),
            controller: _text,
            enabled: !_listening,
            style: AinText.body.copyWith(color: AinColors.text),
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {
              _pending = null; _pendingEdit = null; _pendingDelete = null;
            }),
            onSubmitted: (_) => _prepare(),
            decoration: InputDecoration(labelText: s.voiceInputLabel),
          ),
          const SizedBox(height: AinSizes.gap),
          if (!confirmation) ...[
            BigButton(
              key: const Key('talk-mic'),
              label: _listening ? s.voiceListening : s.voiceMicButton,
              icon: Icons.mic_rounded,
              primary: true,
              onPressed: _listening || _busy ? null : _listen,
            ),
            const SizedBox(height: AinSizes.gap),
            BigButton(key: const Key('talk-parse'), label: s.voiceParseButton,
              onPressed: _busy || _listening ? null : _prepare),
          ] else ...[
            BigButton(
              key: const Key('talk-confirm'),
              label: _pendingDelete != null ? s.voiceConfirmDeleteButton
                  : _pendingEdit != null ? s.voiceConfirmEditButton : s.voiceConfirmButton,
              primary: true,
              onPressed: _busy ? null : _confirm,
            ),
            const SizedBox(height: AinSizes.gap),
            BigButton(key: const Key('talk-cancel'), label: s.voiceCancelButton,
              onPressed: _cancel),
          ],
          const SizedBox(height: AinSizes.gap),
          BigButton(key: const Key('talk-close'), label: s.closeButton, onPressed: widget.onClose),
        ],
      ),
    );
  }
}
