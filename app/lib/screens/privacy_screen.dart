import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../settings/app_settings.dart';
import '../theme/ain_theme.dart';
import '../widgets/ain_row.dart';

/// الخصوصية من «للعيلة» (T15): نص الموافقة، وصف الموافقة بيتغيّر لما يدوس عليه.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(AinSizes.gap),
        children: [
          Semantics(
            header: true,
            child: Text(
              s.familyPrivacy,
              textAlign: TextAlign.center,
              style: AinText.title.copyWith(color: AinColors.primary),
            ),
          ),
          const SizedBox(height: AinSizes.gap),
          Text(s.privacyText, key: const Key('privacy-text'), style: AinText.body.copyWith(color: AinColors.text)),
          const SizedBox(height: AinSizes.padding),
          AinRow(
            key: const Key('privacy-consent'),
            title: s.consentRow,
            value: settings.consent == true ? s.consentAgreed : s.consentRefused,
            onTap: () => settings.setConsent(settings.consent != true),
          ),
        ],
      ),
    );
  }
}
