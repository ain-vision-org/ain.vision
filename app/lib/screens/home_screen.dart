import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/ain_theme.dart';
import '../widgets/big_button.dart';

/// الرئيسية: زرارين كل واحد نص الشاشة، «شوف» و«اتكلم» (قرار 25). الكاميرا والمايك مقفولين هنا.
/// الشريط اللي تحت بيتحط برّه (lib/screens/ain_shell.dart).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSee, required this.onTalk});

  final VoidCallback onSee;
  final VoidCallback onTalk;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.all(AinSizes.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: BigButton(
              key: const Key('home-see'),
              label: s.seeButton,
              icon: Icons.visibility_rounded,
              primary: true,
              expand: true,
              textStyle: AinText.huge,
              onPressed: onSee,
            ),
          ),
          const SizedBox(height: AinSizes.gap),
          Expanded(
            child: BigButton(
              key: const Key('home-talk'),
              label: s.talkButton,
              icon: Icons.mic_rounded,
              expand: true,
              textStyle: AinText.huge,
              onPressed: onTalk,
            ),
          ),
        ],
      ),
    );
  }
}
