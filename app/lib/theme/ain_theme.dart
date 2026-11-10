import 'package:flutter/material.dart';

/// **الملف الوحيد للألوان والخط والمقاسات (قرار 25).** ممنوع أي لون في مكان تاني
/// (test/theme_test.dart بيتأكد).
///
/// الألوان من docs/analysis/05-architecture.md جزء 7.1، وكلهم فوق 10:1 تباين على الخلفية.
abstract final class AinColors {
  /// الخلفية.
  static const background = Color(0xFF0B0C0F);

  /// الأسطح: الزراير الكبيرة والصفوف.
  static const surface = Color(0xFF16171B);

  /// الأساسي (سماوي): الزرار المهم والحاجة المختارة.
  static const primary = Color(0xFF5CD3FF);

  /// الكلام اللي فوق الأساسي.
  static const onPrimary = background;

  /// النص.
  static const text = Color(0xFFF4F7FB);

  /// النص التاني: قيمة الإعداد، والميعاد.
  static const textSecondary = Color(0xFFC2CAD6);

  /// خلفية الكلام اللي بيظهر فوق الكاميرا.
  static const overlay = Color(0xE60B0C0F);
}

/// المقاسات: كبيرة عشان ضعاف البصر، والزراير سهل تتداس.
abstract final class AinSizes {
  static const gap = 16.0;
  static const padding = 24.0;
  static const radius = 20.0;

  /// أقل طول لأي زرار كبير («وقّف»، «اقفل»، «خدته»…).
  static const bigButtonHeight = 96.0;

  /// طول الشريط اللي تحت (الرئيسية، تذكيراتي، الإعدادات).
  static const bottomBarHeight = 96.0;

  /// طول صف في الإعدادات أو تذكيراتي.
  static const rowHeight = 88.0;

  static const iconBig = 72.0;
  static const iconBar = 32.0;
}

/// الخط: Readex Pro جوه التطبيق (رخصة OFL)، مش بيتحمّل من النت.
/// لو ملفات الخط مش متحطوطة في assets/fonts/ (شوف app/README.md)، Flutter بيستخدم خط الموبايل لوحده.
abstract final class AinFonts {
  static const family = 'ReadexPro';
}

/// أحجام الكلام.
abstract final class AinText {
  /// «شوف» و«اتكلم» في الرئيسية.
  static const huge = TextStyle(fontSize: 48, fontWeight: FontWeight.w700, height: 1.2);

  /// اسم التذكير في صفحة التذكير، والكلمة الوحيدة في «اتكلم».
  static const title = TextStyle(fontSize: 40, fontWeight: FontWeight.w700, height: 1.3);

  /// الزراير الكبيرة.
  static const button = TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.3);

  /// الكلام العادي والصفوف.
  static const body = TextStyle(fontSize: 26, fontWeight: FontWeight.w400, height: 1.5);

  /// الشريط اللي تحت.
  static const bar = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.2);

  /// شاشة التشخيص المؤقتة (نسخة debug بس، قرار 29): صغير عشان مايغطّيش الكاميرا.
  static const debug = TextStyle(fontSize: 13, fontWeight: FontWeight.w400, height: 1.3);
}

ThemeData buildAinTheme() {
  const scheme = ColorScheme.dark(
    primary: AinColors.primary,
    onPrimary: AinColors.onPrimary,
    secondary: AinColors.primary,
    onSecondary: AinColors.onPrimary,
    surface: AinColors.background,
    onSurface: AinColors.text,
    surfaceContainer: AinColors.surface,
    onSurfaceVariant: AinColors.textSecondary,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: AinFonts.family,
    scaffoldBackgroundColor: AinColors.background,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: AinColors.text, displayColor: AinColors.text),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AinColors.primary),
  );
}
