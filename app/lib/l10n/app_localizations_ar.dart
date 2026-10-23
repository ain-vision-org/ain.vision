// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppStringsAr extends AppStrings {
  AppStringsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'عين';

  @override
  String get cameraOn => 'الكاميرا شغالة';

  @override
  String get cameraStarting => 'بفتح الكاميرا';

  @override
  String get permissionExplain =>
      'محتاجين الكاميرا عشان نشوف الفلوس والحاجات اللي قدامك. الصور مابتتحفظش.';

  @override
  String get permissionAllowButton => 'اسمح بالكاميرا';

  @override
  String get permissionDeniedExplain =>
      'من غير الكاميرا مش هنقدر نشوف الفلوس ولا نقرالك. لو غيّرت رأيك دوس الزرار.';

  @override
  String get permissionTryAgainButton => 'اسمح بالكاميرا تاني';

  @override
  String get permissionSettingsExplain =>
      'إذن الكاميرا مقفول. عشان تفتحه: دوس الزرار اللي تحت، وبعدين الأذونات، وبعدين الكاميرا، واختار اسمح، وارجع للتطبيق.';

  @override
  String get openSettingsButton => 'افتح الإعدادات';

  @override
  String get permissionRestrictedExplain =>
      'الموبايل مانع الكاميرا للتطبيق ده. اسأل حد يساعدك يفتحها من إعدادات الموبايل.';

  @override
  String get noCamera => 'مش لاقيين كاميرا في الموبايل ده.';

  @override
  String get cameraFailed => 'الكاميرا مافتحتش. ممكن تكون شغالة في تطبيق تاني.';

  @override
  String get tryAgainButton => 'جرّب تاني';
}
