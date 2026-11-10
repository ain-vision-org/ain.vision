import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../navigation/app_nav.dart';
import '../theme/ain_theme.dart';
import '../widgets/big_button.dart';

/// صفحة التذكير الكاملة زي المنبّه: الاسم كبير، والميعاد، و«خدته» و«فكّرني بعد ربع ساعة» (قرار 25، UC-08).
///
/// لسه فاضية: الرنّة والصفحة وهو مقفول (full-screen intent) والتأجيل الفعلي في T13 وT14.
/// دلوقتي الزرارين بيقفلوا الصفحة بس.
class ReminderAlertScreen extends StatelessWidget {
  const ReminderAlertScreen({super.key, required this.alert, required this.onTaken, required this.onSnooze});

  final ReminderAlert alert;
  final VoidCallback onTaken;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(alert.time);
    return Padding(
      padding: const EdgeInsets.all(AinSizes.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    children: [
                      Text(
                        alert.name,
                        key: const Key('alert-name'),
                        textAlign: TextAlign.center,
                        style: AinText.title.copyWith(color: AinColors.text),
                      ),
                      const SizedBox(height: AinSizes.gap),
                      Text(
                        time,
                        key: const Key('alert-time'),
                        textAlign: TextAlign.center,
                        style: AinText.title.copyWith(color: AinColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          BigButton(key: const Key('alert-taken'), label: s.reminderTaken, primary: true, onPressed: onTaken),
          const SizedBox(height: AinSizes.gap),
          BigButton(key: const Key('alert-snooze'), label: s.reminderSnooze, onPressed: onSnooze),
        ],
      ),
    );
  }
}
