import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../reminders/reminder.dart';
import '../reminders/reminder_phrases.dart';
import '../theme/ain_theme.dart';
import '../widgets/ain_row.dart';

/// كل التذكيرات المحفوظة، من «للعيلة» (T14، UC-11): الصف بيفتح تعديل التذكير ومسحه.
class ManageRemindersScreen extends StatelessWidget {
  const ManageRemindersScreen({super.key, required this.reminders, required this.onEdit});

  final List<Reminder> reminders;
  final ValueChanged<int> onEdit;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ListView(
      padding: const EdgeInsets.all(AinSizes.gap),
      children: [
        Semantics(
          header: true,
          child: Text(
            s.manageRemindersTitle,
            textAlign: TextAlign.center,
            style: AinText.title.copyWith(color: AinColors.primary),
          ),
        ),
        const SizedBox(height: AinSizes.gap),
        if (reminders.isEmpty)
          Text(
            s.noReminders,
            key: const Key('manage-empty'),
            textAlign: TextAlign.center,
            style: AinText.body.copyWith(color: AinColors.text),
          ),
        for (final r in reminders) ...[
          AinRow(
            key: Key('manage-${r.id}'),
            title: r.name,
            value: (r.enabled ? s.reminderDetails : s.reminderDetailsOff)(
              clockText(s, r.hour, r.minute),
              r.repeat == ReminderRepeat.daily ? s.repeatDaily : s.repeatOnce,
            ),
            onTap: () => onEdit(r.id),
          ),
          const SizedBox(height: AinSizes.gap),
        ],
      ],
    );
  }
}
