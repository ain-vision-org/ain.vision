import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../reminders/alarm_adapter.dart';
import '../reminders/reminder.dart';
import '../reminders/reminder_service.dart';
import '../theme/ain_theme.dart';
import '../widgets/ain_row.dart';
import '../widgets/big_button.dart';

/// إضافة تذكير بالضغط من «للعيلة» (T13، UC-11، قرار 17): من غير نت، وكلها بـ TalkBack.
/// الاسم بيتكتب أو يتختار من الأسامي الجاهزة، والميعاد من ساعة أندرويد، والتكرار بيتغيّر لما يدوس على الصف.
class AddReminderScreen extends StatefulWidget {
  const AddReminderScreen({super.key, required this.service});

  final ReminderService service;

  @override
  State<AddReminderScreen> createState() => _AddReminderScreenState();
}

enum _Note { saved, nameMissing }

class _AddReminderScreenState extends State<AddReminderScreen> {
  final _name = TextEditingController();
  late TimeOfDay _time = TimeOfDay(
    hour: widget.service.settings.defaultHour,
    minute: widget.service.settings.defaultMinute,
  );
  ReminderRepeat _repeat = ReminderRepeat.daily;
  bool _saving = false;
  _Note? _note;
  AlarmPermissions? _permissions;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _note = _Note.nameMissing);
      return;
    }
    setState(() => _saving = true);
    final permissions = await widget.service.add(
      name: _name.text,
      hour: _time.hour,
      minute: _time.minute,
      repeat: _repeat,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _note = _Note.saved;
      _permissions = permissions;
      _name.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    const gap = SizedBox(height: AinSizes.gap);
    final permissions = _permissions;
    final warning = permissions == null
        ? null
        : !permissions.notifications
        ? s.notificationsDenied
        : !permissions.exactAlarms
        ? s.exactAlarmsDenied
        : null;
    final note = switch (_note) {
      _Note.saved => s.reminderSaved,
      _Note.nameMissing => s.reminderNameMissing,
      null => null,
    };
    return ListView(
      padding: const EdgeInsets.all(AinSizes.gap),
      children: [
        Semantics(
          header: true,
          child: Text(
            s.addReminderTitle,
            textAlign: TextAlign.center,
            style: AinText.title.copyWith(color: AinColors.primary),
          ),
        ),
        gap,
        TextField(
          key: const Key('add-name'),
          controller: _name,
          style: AinText.body.copyWith(color: AinColors.text),
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(labelText: s.reminderNameLabel),
        ),
        gap,
        for (final (key, preset) in [
          ('add-preset-pressure', s.reminderPresetPressure),
          ('add-preset-sugar', s.reminderPresetSugar),
          ('add-preset-doctor', s.reminderPresetDoctor),
        ]) ...[
          AinRow(key: Key(key), title: preset, onTap: () => setState(() => _name.text = preset)),
          gap,
        ],
        AinRow(
          key: const Key('add-time'),
          title: s.reminderTimeLabel,
          value: MaterialLocalizations.of(context).formatTimeOfDay(_time),
          onTap: _pickTime,
        ),
        gap,
        AinRow(
          key: const Key('add-repeat'),
          title: s.reminderRepeatLabel,
          value: _repeat == ReminderRepeat.daily ? s.repeatDaily : s.repeatOnce,
          onTap: () => setState(
            () => _repeat = _repeat == ReminderRepeat.daily ? ReminderRepeat.once : ReminderRepeat.daily,
          ),
        ),
        const SizedBox(height: AinSizes.padding),
        BigButton(key: const Key('add-save'), label: s.saveButton, primary: true, onPressed: _saving ? null : _save),
        if (note != null) ...[
          gap,
          // liveRegion: قارئ الشاشة بيقول النتيجة لوحده.
          Semantics(
            liveRegion: true,
            child: Text(
              note,
              key: const Key('add-note'),
              textAlign: TextAlign.center,
              style: AinText.body.copyWith(color: AinColors.text),
            ),
          ),
        ],
        if (warning != null) ...[
          gap,
          Semantics(
            liveRegion: true,
            child: Text(
              warning,
              key: const Key('add-warning'),
              textAlign: TextAlign.center,
              style: AinText.body.copyWith(color: AinColors.primary),
            ),
          ),
          gap,
          BigButton(
            key: const Key('add-open-settings'),
            label: AppStrings.of(context).openSettingsButton,
            onPressed: widget.service.alarms.openSettings,
          ),
        ],
      ],
    );
  }
}
