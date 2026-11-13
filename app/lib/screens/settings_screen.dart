import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../settings/app_settings.dart';
import '../theme/ain_theme.dart';
import '../widgets/ain_row.dart';
import '../widgets/big_button.dart';

/// الإعدادات: سرعة الكلام والصوت (الصف بيتغيّر لما يدوس عليه)، وتحت جزء «للعيلة» (قرار 25، UC-12).
///
/// كل صف بيتغيّر للي بعده ويسمع مثال، والإعداد بيتحفظ على طول (T15). مصري بس، فمفيش صف لغة.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.onPrivacy,
    required this.onOnboarding,
    required this.onAddReminder,
    required this.onManageReminders,
    this.reminderWarning,
    this.onOpenAppSettings,
  });

  final AppSettings settings;

  /// «الخصوصية» (T15).
  final VoidCallback onPrivacy;
  final VoidCallback onOnboarding;

  /// «إضافة تذكير» بالضغط (T13).
  final VoidCallback onAddReminder;

  /// «تعديل أو مسح تذكير» (T14).
  final VoidCallback onManageReminders;

  /// لو إذن الإشعارات أو المنبّهات مقفول والتذكيرات مش هترن: الشرح، وزرار يفتح إعدادات الموبايل.
  final String? reminderWarning;
  final VoidCallback? onOpenAppSettings;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    const gap = SizedBox(height: AinSizes.gap);
    return ListView(
      padding: const EdgeInsets.all(AinSizes.gap),
      children: [
        AinRow(
          key: const Key('settings-speed'),
          title: s.settingsSpeed,
          value: switch (settings.speed) {
            SpeechSpeed.normal => s.speedNormal,
            SpeechSpeed.faster => s.speedFaster,
            SpeechSpeed.slower => s.speedSlower,
          },
          onTap: settings.nextSpeed,
        ),
        gap,
        AinRow(
          key: const Key('settings-voice'),
          title: s.settingsVoice,
          value: settings.voiceNumber == null ? s.voicePhone : s.voiceNumber('${settings.voiceNumber}'),
          // صوت واحد بس: مفيش حاجة تتغيّر.
          onTap: settings.voices.length > 1 ? settings.nextVoice : null,
        ),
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
        if (reminderWarning != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              reminderWarning!,
              key: const Key('settings-reminder-warning'),
              style: AinText.body.copyWith(color: AinColors.primary),
            ),
          ),
          gap,
          BigButton(
            key: const Key('settings-open-app-settings'),
            label: s.openSettingsButton,
            onPressed: onOpenAppSettings,
          ),
          gap,
        ],
        AinRow(key: const Key('family-add-reminder'), title: s.familyAddReminder, onTap: onAddReminder),
        gap,
        AinRow(key: const Key('family-manage-reminders'), title: s.familyManageReminders, onTap: onManageReminders),
        gap,
        AinRow(key: const Key('family-privacy'), title: s.familyPrivacy, onTap: onPrivacy),
        gap,
        AinRow(key: const Key('family-onboarding'), title: s.familyOnboarding, onTap: onOnboarding),
      ],
    );
  }
}
