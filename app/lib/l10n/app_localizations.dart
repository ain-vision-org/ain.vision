import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppStrings
/// returned by `AppStrings.of(context)`.
///
/// Applications need to include `AppStrings.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppStrings.localizationsDelegates,
///   supportedLocales: AppStrings.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppStrings.supportedLocales
/// property.
abstract class AppStrings {
  AppStrings(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppStrings of(BuildContext context) {
    return Localizations.of<AppStrings>(context, AppStrings)!;
  }

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('ar')];

  /// اسم التطبيق
  ///
  /// In ar, this message translates to:
  /// **'عين'**
  String get appTitle;

  /// وصف الكاميرا لقارئ الشاشة وهي شغالة
  ///
  /// In ar, this message translates to:
  /// **'الكاميرا شغالة'**
  String get cameraOn;

  /// وإحنا بنتأكد من الإذن أو بنفتح الكاميرا
  ///
  /// In ar, this message translates to:
  /// **'بفتح الكاميرا'**
  String get cameraStarting;

  /// شرح قبل طلب إذن الكاميرا أول مرة
  ///
  /// In ar, this message translates to:
  /// **'محتاجين الكاميرا عشان نشوف الفلوس والحاجات اللي قدامك. الصور مابتتحفظش.'**
  String get permissionExplain;

  /// زرار طلب إذن الكاميرا
  ///
  /// In ar, this message translates to:
  /// **'اسمح بالكاميرا'**
  String get permissionAllowButton;

  /// بعد ما المستخدم رفض الإذن مرة
  ///
  /// In ar, this message translates to:
  /// **'من غير الكاميرا مش هنقدر نشوف الفلوس ولا نقرالك. لو غيّرت رأيك دوس الزرار.'**
  String get permissionDeniedExplain;

  /// زرار طلب الإذن تاني بعد الرفض
  ///
  /// In ar, this message translates to:
  /// **'اسمح بالكاميرا تاني'**
  String get permissionTryAgainButton;

  /// لما الإذن مرفوض نهائي ولازم يتفتح من الإعدادات
  ///
  /// In ar, this message translates to:
  /// **'إذن الكاميرا مقفول. عشان تفتحه: دوس الزرار اللي تحت، وبعدين الأذونات، وبعدين الكاميرا، واختار اسمح، وارجع للتطبيق.'**
  String get permissionSettingsExplain;

  /// زرار فتح إعدادات التطبيق
  ///
  /// In ar, this message translates to:
  /// **'افتح الإعدادات'**
  String get openSettingsButton;

  /// لما الإذن ممنوع من الموبايل نفسه (رقابة أبوية مثلًا)
  ///
  /// In ar, this message translates to:
  /// **'الموبايل مانع الكاميرا للتطبيق ده. اسأل حد يساعدك يفتحها من إعدادات الموبايل.'**
  String get permissionRestrictedExplain;

  /// الموبايل مفيهوش كاميرا
  ///
  /// In ar, this message translates to:
  /// **'مش لاقيين كاميرا في الموبايل ده.'**
  String get noCamera;

  /// حصلت مشكلة وإحنا بنفتح الكاميرا
  ///
  /// In ar, this message translates to:
  /// **'الكاميرا مافتحتش. ممكن تكون شغالة في تطبيق تاني.'**
  String get cameraFailed;

  /// زرار إعادة المحاولة
  ///
  /// In ar, this message translates to:
  /// **'جرّب تاني'**
  String get tryAgainButton;

  /// ورقة خمسة جنيه (T07)
  ///
  /// In ar, this message translates to:
  /// **'دي خمسة جنيه'**
  String get money5;

  /// ورقة عشرة جنيه، ورق أو بلاستيك
  ///
  /// In ar, this message translates to:
  /// **'دي عشرة جنيه'**
  String get money10;

  /// ورقة عشرين جنيه، ورق أو بلاستيك
  ///
  /// In ar, this message translates to:
  /// **'دي عشرين جنيه'**
  String get money20;

  /// ورقة خمسين جنيه
  ///
  /// In ar, this message translates to:
  /// **'دي خمسين جنيه'**
  String get money50;

  /// ورقة مية جنيه
  ///
  /// In ar, this message translates to:
  /// **'دي مية جنيه'**
  String get money100;

  /// ورقة ميتين جنيه
  ///
  /// In ar, this message translates to:
  /// **'دي ميتين جنيه'**
  String get money200;

  /// الثقة بين الحد الواطي والحد العالي
  ///
  /// In ar, this message translates to:
  /// **'مش متأكد، قرّب الورقة'**
  String get moneyUnsureCloser;

  /// الثقة بين حد الدوشة والحد الواطي
  ///
  /// In ar, this message translates to:
  /// **'مش متأكد. نوّر شوية أو اقلب الورقة'**
  String get moneyUnsureTip;

  /// لو ملف الموديل مااتفتحش
  ///
  /// In ar, this message translates to:
  /// **'موديل الفلوس مااشتغلش. اقفل التطبيق وافتحه تاني.'**
  String get moneyModelFailed;

  /// بتظهر مرة واحدة لو مفيش صوت عربي متنزّل على الموبايل
  ///
  /// In ar, this message translates to:
  /// **'الصوت العربي مش متاح على الموبايل ده، فالكلام هيظهر مكتوب على الشاشة. نزّل الصوت العربي من إعدادات الموبايل.'**
  String get arabicVoiceMissing;

  /// زرار «شوف» في الرئيسية: الكاميرا والفلوس (قرار 25)
  ///
  /// In ar, this message translates to:
  /// **'شوف'**
  String get seeButton;

  /// زرار «اتكلم» في الرئيسية: المساعد بالكلام (قرار 25)
  ///
  /// In ar, this message translates to:
  /// **'اتكلم'**
  String get talkButton;

  /// الشريط اللي تحت: الرئيسية
  ///
  /// In ar, this message translates to:
  /// **'الرئيسية'**
  String get tabHome;

  /// الشريط اللي تحت: تذكيراتي
  ///
  /// In ar, this message translates to:
  /// **'تذكيراتي'**
  String get tabReminders;

  /// الشريط اللي تحت: الإعدادات
  ///
  /// In ar, this message translates to:
  /// **'الإعدادات'**
  String get tabSettings;

  /// زرار «وقّف» في «شوف»: الكاميرا تقفل ويرجع للرئيسية
  ///
  /// In ar, this message translates to:
  /// **'وقّف'**
  String get stopButton;

  /// زرار «اقفل» في «اتكلم»: الكلام يقف ويرجع للرئيسية
  ///
  /// In ar, this message translates to:
  /// **'اقفل'**
  String get closeButton;

  /// الكلمة الوحيدة في «اتكلم» لحد T18 (بعدها «سامعك» أو «بيرد»)
  ///
  /// In ar, this message translates to:
  /// **'قريبًا'**
  String get talkNotReady;

  /// تذكيراتي فاضية (UC-11)
  ///
  /// In ar, this message translates to:
  /// **'مفيش مواعيد النهارده'**
  String get remindersEmpty;

  /// صف سرعة الكلام في الإعدادات
  ///
  /// In ar, this message translates to:
  /// **'سرعة الكلام'**
  String get settingsSpeed;

  /// قيمة سرعة الكلام: عادي
  ///
  /// In ar, this message translates to:
  /// **'عادي'**
  String get speedNormal;

  /// صف الصوت في الإعدادات
  ///
  /// In ar, this message translates to:
  /// **'الصوت'**
  String get settingsVoice;

  /// قيمة الصوت لحد T09: صوت الموبايل
  ///
  /// In ar, this message translates to:
  /// **'صوت الموبايل'**
  String get voicePhone;

  /// عنوان جزء «للعيلة» في الإعدادات
  ///
  /// In ar, this message translates to:
  /// **'للعيلة'**
  String get familySection;

  /// صف إضافة تذكير بالضغط في «للعيلة» (T13)
  ///
  /// In ar, this message translates to:
  /// **'إضافة تذكير'**
  String get familyAddReminder;

  /// صف الخصوصية في «للعيلة» (T15)
  ///
  /// In ar, this message translates to:
  /// **'الخصوصية'**
  String get familyPrivacy;

  /// صف إعادة أول تشغيل في «للعيلة»
  ///
  /// In ar, this message translates to:
  /// **'أول تشغيل'**
  String get familyOnboarding;

  /// أول تشغيل، خطوة 1
  ///
  /// In ar, this message translates to:
  /// **'الموافقة'**
  String get onboardingConsentTitle;

  /// أول تشغيل، خطوة 1: جملة الموافقة (UC-01)
  ///
  /// In ar, this message translates to:
  /// **'أهلًا. قبل ما نبدأ: الصور بتتبعت للتحليل ومابتتحفظش. موافق؟'**
  String get onboardingConsentText;

  /// أول تشغيل، خطوة 2: اختيار الصوت (T15)
  ///
  /// In ar, this message translates to:
  /// **'الصوت'**
  String get onboardingVoiceTitle;

  /// أول تشغيل، خطوة 3: الأذونات (T15)
  ///
  /// In ar, this message translates to:
  /// **'الأذونات'**
  String get onboardingPermissionsTitle;

  /// زرار الموافقة في أول تشغيل
  ///
  /// In ar, this message translates to:
  /// **'موافق'**
  String get agreeButton;

  /// زرار الخطوة اللي بعدها في أول تشغيل
  ///
  /// In ar, this message translates to:
  /// **'التالي'**
  String get nextButton;

  /// زرار آخر خطوة في أول تشغيل
  ///
  /// In ar, this message translates to:
  /// **'خلصت'**
  String get doneButton;

  /// زرار «خدته» في صفحة التذكير (UC-08)
  ///
  /// In ar, this message translates to:
  /// **'خدته'**
  String get reminderTaken;

  /// زرار التأجيل في صفحة التذكير (UC-08)
  ///
  /// In ar, this message translates to:
  /// **'فكّرني بعد ربع ساعة'**
  String get reminderSnooze;
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  Future<AppStrings> load(Locale locale) {
    return SynchronousFuture<AppStrings>(lookupAppStrings(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}

AppStrings lookupAppStrings(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppStringsAr();
  }

  throw FlutterError(
    'AppStrings.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
