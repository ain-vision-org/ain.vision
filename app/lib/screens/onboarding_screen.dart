import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../navigation/app_nav.dart';
import '../theme/ain_theme.dart';
import '../widgets/big_button.dart';

/// أول تشغيل: 3 خطوات (الموافقة، والصوت، والأذونات)، وحد من العيلة بيعمله (قرار 25، UC-01).
///
/// لسه فاضية: حفظ الموافقة، واختيار الصوت، وطلب الأذونات، وإنه يفتح لوحده أول مرة في T15.
/// دلوقتي بيتفتح من «أول تشغيل» في جزء «للعيلة».
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key, required this.step, required this.onNext});

  final OnboardingStep step;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (title, text, button) = switch (step) {
      OnboardingStep.consent => (s.onboardingConsentTitle, s.onboardingConsentText, s.agreeButton),
      OnboardingStep.voice => (s.onboardingVoiceTitle, null, s.nextButton),
      OnboardingStep.permissions => (s.onboardingPermissionsTitle, null, s.doneButton),
    };
    return Padding(
      padding: const EdgeInsets.all(AinSizes.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: AinSizes.padding),
              children: [
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    title,
                    key: const Key('onboarding-title'),
                    textAlign: TextAlign.center,
                    style: AinText.title.copyWith(color: AinColors.primary),
                  ),
                ),
                if (text != null) ...[
                  const SizedBox(height: AinSizes.padding),
                  Text(text, textAlign: TextAlign.center, style: AinText.body.copyWith(color: AinColors.text)),
                ],
              ],
            ),
          ),
          BigButton(key: const Key('onboarding-next'), label: button, primary: true, onPressed: onNext),
        ],
      ),
    );
  }
}
