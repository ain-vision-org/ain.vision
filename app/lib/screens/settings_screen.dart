import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/ain_theme.dart';
import '../widgets/ain_row.dart';

/// الإعدادات: سرعة الكلام والصوت (الصف بيتغيّر لما يدوس عليه)، وتحت جزء «للعيلة» (قرار 25، UC-12).
///
/// لسه فاضية: تغيير السرعة والصوت وحفظهم والخصوصية في T15.
/// «إضافة تذكير» (T13) و«أول تشغيل» شغالين.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.onOnboarding, required this.onAddReminder});

  final VoidCallback onOnboarding;

  /// «إضافة تذكير» بالضغط (T13).
  final VoidCallback onAddReminder;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    const gap = SizedBox(height: AinSizes.gap);
    return ListView(
      padding: const EdgeInsets.all(AinSizes.gap),
      children: [
        AinRow(key: const Key('settings-speed'), title: s.settingsSpeed, value: s.speedNormal, onTap: null),
        gap,
        AinRow(key: const Key('settings-voice'), title: s.settingsVoice, value: s.voicePhone, onTap: null),
        const SizedBox(height: AinSizes.padding * 2),
        Semantics(
          header: true,
          child: Text(
            s.familySection,
            key: const Key('settings-family'),
            style: AinText.title.copyWith(color: AinColors.primary),
          ),
        ),
        gap,
        AinRow(key: const Key('family-add-reminder'), title: s.familyAddReminder, onTap: onAddReminder),
        gap,
        AinRow(key: const Key('family-privacy'), title: s.familyPrivacy, onTap: null),
        gap,
        AinRow(key: const Key('family-onboarding'), title: s.familyOnboarding, onTap: onOnboarding),
      ],
    );
  }
}
