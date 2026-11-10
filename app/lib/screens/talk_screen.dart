import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/ain_theme.dart';
import '../widgets/big_button.dart';

/// «اتكلم»: كلمة واحدة وزرار كبير «اقفل» (قرار 25). **من غير كاميرا.**
///
/// لسه فاضية: المايك والمحادثة في T18 (الكلمة هتبقى «سامعك» أو «بيرد»). مفيش مايك بيفتح هنا دلوقتي.
class TalkScreen extends StatelessWidget {
  const TalkScreen({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.all(AinSizes.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Center(
              // liveRegion: لما الكلمة تتغير (T18) قارئ الشاشة بيقولها لوحده.
              child: Semantics(
                liveRegion: true,
                child: Text(
                  s.talkNotReady,
                  key: const Key('talk-word'),
                  textAlign: TextAlign.center,
                  style: AinText.title.copyWith(color: AinColors.text),
                ),
              ),
            ),
          ),
          BigButton(key: const Key('talk-close'), label: s.closeButton, primary: true, onPressed: onClose),
        ],
      ),
    );
  }
}
