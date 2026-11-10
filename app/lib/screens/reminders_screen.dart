import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/ain_theme.dart';
import '../widgets/ain_row.dart';

/// تذكيراتي: قايمة النهارده، والصف كله زرار بيتقري لما يدوس عليه (قرار 25، UC-11).
///
/// لسه فاضية: التذكيرات نفسها في T13، والقراية لما يدوس على الصف في T14.
/// [items] نص كل صف زي ما هيتقري.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key, this.items = const [], this.onRead});

  final List<String> items;

  /// لما يدوس على صف (T14).
  final ValueChanged<int>? onRead;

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
        title: items[i],
        onTap: onRead == null ? null : () => onRead(i),
      ),
    );
  }
}
