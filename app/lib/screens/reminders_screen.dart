import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../reminders/reminder_phrases.dart';
import '../theme/ain_theme.dart';
import '../widgets/ain_row.dart';

/// تذكيراتي: قايمة النهارده بالترتيب، والصف كله زرار (قرار 25، UC-11). لما يدوس عليه بيتقري:
/// «ميعاد X الساعة Y. الساعة دلوقتي Z، فاضل W» (T14). مفيش زرار قراية لوحده.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key, this.items = const [], this.onRead});

  final List<TodayReminder> items;

  /// لما يدوس على صف.
  final ValueChanged<TodayReminder>? onRead;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AinSizes.padding),
          child: Text(
            s.remindersEmpty,
            key: const Key('reminders-empty'),
            textAlign: TextAlign.center,
            style: AinText.body.copyWith(color: AinColors.text),
          ),
        ),
      );
    }
    final onRead = this.onRead;
    return ListView.separated(
      padding: const EdgeInsets.all(AinSizes.gap),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: AinSizes.gap),
      itemBuilder: (context, i) => AinRow(
        key: Key('reminder-$i'),
        title: items[i].reminder.name,
        value: clockText(s, items[i].at.hour, items[i].at.minute),
        onTap: onRead == null ? null : () => onRead(items[i]),
      ),
    );
  }
}
