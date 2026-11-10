import 'package:flutter/material.dart';

import '../theme/ain_theme.dart';

/// زرار كبير بكلمة قصيرة، وقارئ الشاشة بيقول الكلمة نفسها بس (7.1).
///
/// لو [onPressed] بـ null: الزرار لسه مش متوصّل (هيتوصّل في تاسكه)، فقارئ الشاشة بيقول إنه مش شغال.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.expand = false,
    this.textStyle = AinText.button,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// السماوي (الحاجة المهمة)، ولا السطح الغامق.
  final bool primary;

  /// ياخد كل المساحة اللي حواليه (زي «شوف» و«اتكلم» في الرئيسية).
  final bool expand;
  final TextStyle textStyle;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AinColors.onPrimary : AinColors.text;
    final bg = primary ? AinColors.primary : AinColors.surface;
    final icon = this.icon;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) Icon(icon, size: AinSizes.iconBig, color: fg),
        if (icon != null) const SizedBox(height: AinSizes.gap / 2),
        Text(label, textAlign: TextAlign.center, style: textStyle.copyWith(color: fg)),
      ],
    );
    final button = Material(
      color: bg,
      borderRadius: BorderRadius.circular(AinSizes.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AinSizes.bigButtonHeight, minWidth: double.infinity),
          child: Padding(
            padding: const EdgeInsets.all(AinSizes.gap),
            child: Center(child: content),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: expand ? SizedBox.expand(child: button) : button,
    );
  }
}
