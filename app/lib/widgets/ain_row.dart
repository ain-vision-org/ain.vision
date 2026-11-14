import 'package:flutter/material.dart';

import '../theme/ain_theme.dart';

/// صف كبير الصف كله زرار: في الإعدادات (الاسم والقيمة) وفي تذكيراتي (نص التذكير).
///
/// قارئ الشاشة بيقول اسم الصف وقيمته (7.1). لو [onTap] بـ null: الصف لسه مش متوصّل
/// (هيتوصّل في تاسكه)، فقارئ الشاشة بيقول إنه مش شغال.
class AinRow extends StatelessWidget {
  const AinRow({super.key, required this.title, this.value, required this.onTap, this.selected});

  final String title;
  final String? value;
  final VoidCallback? onTap;

  /// لو الصف اختيار من كذا حاجة (زي الصوت): مختار ولا لأ. بيبان بإطار سماوي.
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: title,
      value: value,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: AinColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AinSizes.radius),
          side: selected == true ? const BorderSide(color: AinColors.primary, width: 4) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AinSizes.rowHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AinSizes.padding, vertical: AinSizes.gap),
              // الاسم فوق والقيمة تحته: الكلام الكبير مايخرجش برّه الشاشة مهما كان طويل.
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: AinText.body.copyWith(color: AinColors.text)),
                  if (value != null) Text(value, style: AinText.body.copyWith(color: AinColors.textSecondary)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
