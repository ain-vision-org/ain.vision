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
  /// **'لما تدوس «اقرأ المكتوب»، التطبيق ممكن يبعت لقطة واحدة لسيرفر القراءة. الصورة والنص مابيتخزنوش عندنا. توافق على إرسال اللقطة لما تطلب القراءة؟'**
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

  /// كذا ورقة قدام الكاميرا (T11a). bills زي «ورقتين بعشرين»، وtotal المجموع بالكلام
  ///
  /// In ar, this message translates to:
  /// **'قدامك {bills}، مجموعهم {total} جنيه'**
  String moneyScene(String bills, String total);

  /// ورق من نفس القيمة جوه جملة المشهد: «ورقتين بعشرين»
  ///
  /// In ar, this message translates to:
  /// **'{bills} ب{value}'**
  String moneyGroup(String bills, String value);

  /// بيوصل حاجتين بـ«و»: «ورقة بخمسين وورقتين بعشرين»، و«خمسة وعشرين»
  ///
  /// In ar, this message translates to:
  /// **'{first} و{second}'**
  String andJoin(String first, String second);

  /// «مش متأكد» على ورقة، وفيه ورقة تانية اتقالت (المتوسط بين الحدّين)
  ///
  /// In ar, this message translates to:
  /// **'فيه ورقة تانية مش متأكد منها، قرّبها لوحدها'**
  String get moneyUnsureOtherCloser;

  /// «مش متأكد» على ورقة، وفيه ورقة تانية اتقالت (المتوسط تحت الحد الواطي)
  ///
  /// In ar, this message translates to:
  /// **'فيه ورقة تانية مش متأكد منها. نوّر شوية أو اقلبها'**
  String get moneyUnsureOtherTip;

  /// الضغطة على «شوف» ومفيش ورق قدام الكاميرا
  ///
  /// In ar, this message translates to:
  /// **'مش شايف فلوس قدامي'**
  String get moneyNothing;

  /// وصف الضغطة على الكاميرا في «شوف» لقارئ الشاشة (لحد T23)
  ///
  /// In ar, this message translates to:
  /// **'دوس عشان أعيد اللي قدامك'**
  String get seeRepeatHint;

  /// ورقة واحدة جوه جملة المشهد
  ///
  /// In ar, this message translates to:
  /// **'ورقة'**
  String get billOne;

  /// ورقتين جوه جملة المشهد
  ///
  /// In ar, this message translates to:
  /// **'ورقتين'**
  String get billTwo;

  /// من 3 لـ 10 ورقات: «تلات ورقات»
  ///
  /// In ar, this message translates to:
  /// **'{count} ورقات'**
  String billsFew(String count);

  /// 11 ورقة أو أكتر: «حداشر ورقة»
  ///
  /// In ar, this message translates to:
  /// **'{count} ورقة'**
  String billsMany(String count);

  /// العدد 3 قبل «ورقات» أو «آلاف»
  ///
  /// In ar, this message translates to:
  /// **'تلات'**
  String get count3;

  /// العدد 4 قبل «ورقات» أو «آلاف»
  ///
  /// In ar, this message translates to:
  /// **'أربع'**
  String get count4;

  /// العدد 5 قبل «ورقات» أو «آلاف»
  ///
  /// In ar, this message translates to:
  /// **'خمس'**
  String get count5;

  /// العدد 6 قبل «ورقات» أو «آلاف»
  ///
  /// In ar, this message translates to:
  /// **'ست'**
  String get count6;

  /// العدد 7 قبل «ورقات» أو «آلاف»
  ///
  /// In ar, this message translates to:
  /// **'سبع'**
  String get count7;

  /// العدد 8 قبل «ورقات» أو «آلاف»
  ///
  /// In ar, this message translates to:
  /// **'تمن'**
  String get count8;

  /// العدد 9 قبل «ورقات» أو «آلاف»
  ///
  /// In ar, this message translates to:
  /// **'تسع'**
  String get count9;

  /// العدد 10 قبل «ورقات» أو «آلاف»
  ///
  /// In ar, this message translates to:
  /// **'عشر'**
  String get count10;

  /// الرقم 0 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'صفر'**
  String get num0;

  /// الرقم 1 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'واحد'**
  String get num1;

  /// الرقم 2 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'اتنين'**
  String get num2;

  /// الرقم 3 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تلاتة'**
  String get num3;

  /// الرقم 4 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'أربعة'**
  String get num4;

  /// الرقم 5 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'خمسة'**
  String get num5;

  /// الرقم 6 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'ستة'**
  String get num6;

  /// الرقم 7 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'سبعة'**
  String get num7;

  /// الرقم 8 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تمانية'**
  String get num8;

  /// الرقم 9 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تسعة'**
  String get num9;

  /// الرقم 10 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'عشرة'**
  String get num10;

  /// الرقم 11 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'حداشر'**
  String get num11;

  /// الرقم 12 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'اتناشر'**
  String get num12;

  /// الرقم 13 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تلاتاشر'**
  String get num13;

  /// الرقم 14 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'أربعتاشر'**
  String get num14;

  /// الرقم 15 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'خمستاشر'**
  String get num15;

  /// الرقم 16 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'ستاشر'**
  String get num16;

  /// الرقم 17 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'سبعتاشر'**
  String get num17;

  /// الرقم 18 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تمنتاشر'**
  String get num18;

  /// الرقم 19 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تسعتاشر'**
  String get num19;

  /// الرقم 20 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'عشرين'**
  String get num20;

  /// الرقم 30 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تلاتين'**
  String get num30;

  /// الرقم 40 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'أربعين'**
  String get num40;

  /// الرقم 50 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'خمسين'**
  String get num50;

  /// الرقم 60 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'ستين'**
  String get num60;

  /// الرقم 70 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'سبعين'**
  String get num70;

  /// الرقم 80 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تمانين'**
  String get num80;

  /// الرقم 90 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تسعين'**
  String get num90;

  /// الرقم 100 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'مية'**
  String get num100;

  /// الرقم 200 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'ميتين'**
  String get num200;

  /// الرقم 300 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تلتمية'**
  String get num300;

  /// الرقم 400 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'ربعمية'**
  String get num400;

  /// الرقم 500 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'خمسمية'**
  String get num500;

  /// الرقم 600 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'ستمية'**
  String get num600;

  /// الرقم 700 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'سبعمية'**
  String get num700;

  /// الرقم 800 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تمنمية'**
  String get num800;

  /// الرقم 900 في المجموع
  ///
  /// In ar, this message translates to:
  /// **'تسعمية'**
  String get num900;

  /// ألف في المجموع
  ///
  /// In ar, this message translates to:
  /// **'ألف'**
  String get numThousand;

  /// ألفين في المجموع
  ///
  /// In ar, this message translates to:
  /// **'ألفين'**
  String get numTwoThousand;

  /// من 3 لـ 10 آلاف: «تلات آلاف»
  ///
  /// In ar, this message translates to:
  /// **'{count} آلاف'**
  String numThousandsFew(String count);

  /// 11 ألف أو أكتر: «حداشر ألف»
  ///
  /// In ar, this message translates to:
  /// **'{count} ألف'**
  String numThousandsMany(String count);

  /// عنوان شاشة التشخيص فوق الكاميرا (debug بس، T11a)
  ///
  /// In ar, this message translates to:
  /// **'تشخيص (نسخة التجربة بس)'**
  String get diagTitle;

  /// التشخيص: وقت كل جزء
  ///
  /// In ar, this message translates to:
  /// **'تجهيز {prepare} · موديل {model} · منطق {logic} · صوت {speech} · بين اللقطات {gap} (مللي ثانية)'**
  String diagTimes(
    String prepare,
    String model,
    String logic,
    String speech,
    String gap,
  );

  /// التشخيص: الموديل شغال على CPU ولا GPU
  ///
  /// In ar, this message translates to:
  /// **'{backend} · {threads} threads'**
  String diagBackend(String backend, String threads);

  /// التشخيص: الـ GPU فشل
  ///
  /// In ar, this message translates to:
  /// **'الـ GPU مااشتغلش، رجعنا CPU'**
  String get diagGpuFailed;

  /// التشخيص: زرار تجربة الـ GPU
  ///
  /// In ar, this message translates to:
  /// **'جرّب GPU'**
  String get diagTryGpu;

  /// التشخيص: زرار الرجوع للـ CPU
  ///
  /// In ar, this message translates to:
  /// **'ارجع CPU'**
  String get diagUseCpu;

  /// التشخيص: ليه ساكت
  ///
  /// In ar, this message translates to:
  /// **'السبب: {reason}'**
  String diagQuiet(String reason);

  /// التشخيص: كل ورقة
  ///
  /// In ar, this message translates to:
  /// **'#{id} {label} {confidence} · متوسط {average} ({frames}/{needed})'**
  String diagBill(
    String id,
    String label,
    String confidence,
    String average,
    String frames,
    String needed,
  );

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'اتكلم'**
  String get diagQuietSpoke;

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'مفيش ورق فوق حد الدوشة'**
  String get diagQuietNoBills;

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'مش فلوس مصرية'**
  String get diagQuietNotMoney;

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'بيجمّع لقطات'**
  String get diagQuietCollecting;

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'مستني باقي الورق'**
  String get diagQuietSettling;

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'اتقالت ومفيش تغيير'**
  String get diagQuietAlreadySaid;

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'نفس المشهد اتقال من شوية'**
  String get diagQuietCooldown;

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'مستني قبل «مش متأكد»'**
  String get diagQuietUnsureHold;

  /// التشخيص: سبب السكوت
  ///
  /// In ar, this message translates to:
  /// **'«مش متأكد» اتقالت من شوية'**
  String get diagQuietUnsureRepeat;

  /// بيتقال لما التذكير يرن (صفحة التذكير، UC-08)
  ///
  /// In ar, this message translates to:
  /// **'ميعاد {name}'**
  String reminderNow(String name);

  /// عنوان شاشة إضافة تذكير بالضغط في «للعيلة» (T13)
  ///
  /// In ar, this message translates to:
  /// **'تذكير جديد'**
  String get addReminderTitle;

  /// خانة كتابة اسم التذكير
  ///
  /// In ar, this message translates to:
  /// **'اسم التذكير'**
  String get reminderNameLabel;

  /// اسم جاهز للتذكير
  ///
  /// In ar, this message translates to:
  /// **'دوا الضغط'**
  String get reminderPresetPressure;

  /// اسم جاهز للتذكير
  ///
  /// In ar, this message translates to:
  /// **'دوا السكر'**
  String get reminderPresetSugar;

  /// اسم جاهز للتذكير
  ///
  /// In ar, this message translates to:
  /// **'ميعاد الدكتور'**
  String get reminderPresetDoctor;

  /// صف ميعاد التذكير
  ///
  /// In ar, this message translates to:
  /// **'الميعاد'**
  String get reminderTimeLabel;

  /// صف تكرار التذكير
  ///
  /// In ar, this message translates to:
  /// **'التكرار'**
  String get reminderRepeatLabel;

  /// التذكير بيرن مرة واحدة
  ///
  /// In ar, this message translates to:
  /// **'مرة واحدة'**
  String get repeatOnce;

  /// التذكير بيرن كل يوم
  ///
  /// In ar, this message translates to:
  /// **'كل يوم'**
  String get repeatDaily;

  /// زرار حفظ التذكير
  ///
  /// In ar, this message translates to:
  /// **'احفظ'**
  String get saveButton;

  /// حفظ من غير اسم
  ///
  /// In ar, this message translates to:
  /// **'اكتب اسم التذكير أو اختار واحد من اللي فوق'**
  String get reminderNameMissing;

  /// بعد حفظ التذكير
  ///
  /// In ar, this message translates to:
  /// **'اتحفظ التذكير'**
  String get reminderSaved;

  /// إذن الإشعارات اترفض (11-edge-cases)
  ///
  /// In ar, this message translates to:
  /// **'إذن الإشعارات مقفول، فالتذكيرات مش هترن. دوس الزرار، وبعدين الإشعارات، واسمح بيها.'**
  String get notificationsDenied;

  /// إذن المنبّهات في وقتها بالظبط اترفض (11-edge-cases)
  ///
  /// In ar, this message translates to:
  /// **'إذن المنبّهات مقفول، فالتذكير ممكن يتأخر شوية. دوس الزرار واسمح بالمنبّهات والتذكيرات.'**
  String get exactAlarmsDenied;

  /// اسم قناة الإشعارات في إعدادات الموبايل
  ///
  /// In ar, this message translates to:
  /// **'التذكيرات'**
  String get reminderChannelName;

  /// صف في «تذكيراتي» بيتقري لما يدوس عليه (UC-11، 08-voice)
  ///
  /// In ar, this message translates to:
  /// **'ميعاد {name} الساعة {time}. الساعة دلوقتي {now}، فاضل {left}'**
  String reminderUpcoming(String name, String time, String now, String left);

  /// صف تذكير ميعاده عدّى النهارده (UC-11)
  ///
  /// In ar, this message translates to:
  /// **'ميعاد {name} كان الساعة {time}، وعدّى من {ago}'**
  String reminderPassed(String name, String time, String ago);

  /// الساعة بالكلام: «9 بالليل»
  ///
  /// In ar, this message translates to:
  /// **'{time} {period}'**
  String clockTime(String time, String period);

  /// من 4 الفجر لـ 11
  ///
  /// In ar, this message translates to:
  /// **'الصبح'**
  String get periodMorning;

  /// من 12 لـ 3
  ///
  /// In ar, this message translates to:
  /// **'الضهر'**
  String get periodNoon;

  /// من 4 لـ 6
  ///
  /// In ar, this message translates to:
  /// **'العصر'**
  String get periodAfternoon;

  /// من 7 بالليل لـ 3 الفجر
  ///
  /// In ar, this message translates to:
  /// **'بالليل'**
  String get periodNight;

  /// مدة بالدقايق
  ///
  /// In ar, this message translates to:
  /// **'{m} دقيقة'**
  String durationMinutes(String m);

  /// مدة بالساعات
  ///
  /// In ar, this message translates to:
  /// **'{h} ساعة'**
  String durationHours(String h);

  /// مدة بالساعات والدقايق
  ///
  /// In ar, this message translates to:
  /// **'{h} ساعة و{m} دقيقة'**
  String durationHoursMinutes(String h, String m);

  /// صف في «للعيلة» (T14)
  ///
  /// In ar, this message translates to:
  /// **'تعديل أو مسح تذكير'**
  String get familyManageReminders;

  /// عنوان شاشة تعديل ومسح التذكيرات
  ///
  /// In ar, this message translates to:
  /// **'التذكيرات'**
  String get manageRemindersTitle;

  /// مفيش ولا تذكير محفوظ
  ///
  /// In ar, this message translates to:
  /// **'مفيش تذكيرات'**
  String get noReminders;

  /// عنوان شاشة تعديل تذكير
  ///
  /// In ar, this message translates to:
  /// **'تعديل التذكير'**
  String get editReminderTitle;

  /// زرار مسح تذكير
  ///
  /// In ar, this message translates to:
  /// **'امسح'**
  String get deleteButton;

  /// تأكيد المسح (UC-11)
  ///
  /// In ar, this message translates to:
  /// **'أمسح تذكير {name}؟'**
  String deleteConfirm(String name);

  /// تأكيد المسح
  ///
  /// In ar, this message translates to:
  /// **'أيوه، امسح'**
  String get confirmDeleteYes;

  /// إلغاء المسح
  ///
  /// In ar, this message translates to:
  /// **'لأ'**
  String get confirmDeleteNo;

  /// بعد المسح
  ///
  /// In ar, this message translates to:
  /// **'اتمسح التذكير'**
  String get reminderDeleted;

  /// تفاصيل التذكير في قايمة التعديل: «9 بالليل، كل يوم»
  ///
  /// In ar, this message translates to:
  /// **'{time}، {repeat}'**
  String reminderDetails(String time, String repeat);

  /// تفاصيل تذكير مقفول في قايمة التعديل
  ///
  /// In ar, this message translates to:
  /// **'{time}، {repeat}، مقفول'**
  String reminderDetailsOff(String time, String repeat);

  /// نص الموافقة والخصوصية (T15، UC-01، 09-data-privacy)
  ///
  /// In ar, this message translates to:
  /// **'الفلوس والتذكيرات على الموبايل. لو وافقت هنا ودست «اقرأ المكتوب»، التطبيق بيبعت لقطة واحدة لسيرفر القراءة. الصورة والنص مابيتخزنوش عندنا. المايك بيفتح لما تدوس زر المايك، والتعرف على الكلام بيتم على الموبايل. لو مش متاح، تقدر تكتب الأمر. التطبيق مابيكشفش الفلوس المزوّرة.'**
  String get privacyText;

  /// رفض الموافقة في أول تشغيل
  ///
  /// In ar, this message translates to:
  /// **'مش موافق'**
  String get disagreeButton;

  /// بعد رفض الموافقة (UC-01)
  ///
  /// In ar, this message translates to:
  /// **'الفلوس والتذكيرات والأوامر المحلية لسه شغالة. تقدر تفعّل قراءة الصور من «للعيلة».'**
  String get consentRefusedNote;

  /// مثال الصوت لما يختار صوت أو يغيّر السرعة
  ///
  /// In ar, this message translates to:
  /// **'أهلًا، أنا عين. ده صوتي.'**
  String get voiceSample;

  /// اسم صوت في الاختيار: «صوت 1»
  ///
  /// In ar, this message translates to:
  /// **'صوت {n}'**
  String voiceNumber(String n);

  /// سرعة الكلام: أسرع
  ///
  /// In ar, this message translates to:
  /// **'أسرع'**
  String get speedFaster;

  /// سرعة الكلام: أبطأ
  ///
  /// In ar, this message translates to:
  /// **'أبطأ'**
  String get speedSlower;

  /// صف إذن الكاميرا في أول تشغيل
  ///
  /// In ar, this message translates to:
  /// **'الكاميرا'**
  String get permissionCameraRow;

  /// صف إذن الإشعارات في أول تشغيل (T13)
  ///
  /// In ar, this message translates to:
  /// **'الإشعارات والتذكيرات'**
  String get permissionNotificationsRow;

  /// صف إذن صفحة التذكير الكاملة في أول تشغيل (T13)
  ///
  /// In ar, this message translates to:
  /// **'صفحة التذكير الكاملة'**
  String get permissionFullScreenRow;

  /// قيمة إذن مسموح
  ///
  /// In ar, this message translates to:
  /// **'مسموح'**
  String get permissionAllowed;

  /// قيمة إذن لسه ماتطلبش أو مقفول
  ///
  /// In ar, this message translates to:
  /// **'دوس عشان تسمح'**
  String get permissionNotYet;

  /// شرح صوتي قصير بعد أول تشغيل (UC-01)
  ///
  /// In ar, this message translates to:
  /// **'دوس شوف عشان الفلوس واللي قدامك، واتكلم عشان المساعد'**
  String get onboardingIntro;

  /// قيمة الموافقة في الخصوصية
  ///
  /// In ar, this message translates to:
  /// **'موافق'**
  String get consentAgreed;

  /// قيمة الموافقة في الخصوصية
  ///
  /// In ar, this message translates to:
  /// **'مش موافق'**
  String get consentRefused;

  /// صف الموافقة في شاشة الخصوصية (بيتغيّر لما يدوس)
  ///
  /// In ar, this message translates to:
  /// **'الموافقة'**
  String get consentRow;

  /// اللقطة ضلمة (UC-13، 11-edge-cases)
  ///
  /// In ar, this message translates to:
  /// **'النور ضعيف، أشغّل الكشاف؟'**
  String get qualityDark;

  /// الكاميرا متغطية أو بتبص في حاجة ضلمة خالص (11-edge-cases)
  ///
  /// In ar, this message translates to:
  /// **'الكاميرا متغطية'**
  String get qualityCovered;

  /// اللقطة مهزوزة (UC-13)
  ///
  /// In ar, this message translates to:
  /// **'ثبّت الموبايل'**
  String get qualityBlurry;

  /// الحاجة مقصوصة من الشمال (UC-13)
  ///
  /// In ar, this message translates to:
  /// **'حرّك الموبايل شوية لشمال'**
  String get qualityMoveLeft;

  /// الحاجة مقصوصة من اليمين (UC-13)
  ///
  /// In ar, this message translates to:
  /// **'حرّك الموبايل شوية ليمين'**
  String get qualityMoveRight;

  /// الحاجة مقصوصة من فوق (UC-13)
  ///
  /// In ar, this message translates to:
  /// **'حرّك الموبايل شوية لفوق'**
  String get qualityMoveUp;

  /// الحاجة مقصوصة من تحت (UC-13)
  ///
  /// In ar, this message translates to:
  /// **'حرّك الموبايل شوية لتحت'**
  String get qualityMoveDown;

  /// الحاجة أكبر من اللقطة: مقصوصة من الناحيتين (UC-13)
  ///
  /// In ar, this message translates to:
  /// **'بعّد الموبايل شوية'**
  String get qualityMoveBack;

  /// No description provided for @moneyCountButton.
  ///
  /// In ar, this message translates to:
  /// **'معايا كام؟'**
  String get moneyCountButton;

  /// No description provided for @moneyCountEndButton.
  ///
  /// In ar, this message translates to:
  /// **'خلّص العدّ'**
  String get moneyCountEndButton;

  /// No description provided for @moneyCountResetButton.
  ///
  /// In ar, this message translates to:
  /// **'صفّر العدّ'**
  String get moneyCountResetButton;

  /// No description provided for @moneyCountStart.
  ///
  /// In ar, this message translates to:
  /// **'بدأنا العدّ من صفر. ورّيني الورق اللي عايز تجمعه، وبعد ما تسمع المجموع شيل كل الورق قبل المجموعة اللي بعدها.'**
  String get moneyCountStart;

  /// No description provided for @moneyCountRepeatHint.
  ///
  /// In ar, this message translates to:
  /// **'اضغط عشان تسمع مجموع العدّ.'**
  String get moneyCountRepeatHint;

  /// No description provided for @moneyCountClear.
  ///
  /// In ar, this message translates to:
  /// **'شيل كل الورق من قدام الكاميرا قبل الدفعة اللي بعدها.'**
  String get moneyCountClear;

  /// No description provided for @moneyCountReady.
  ///
  /// In ar, this message translates to:
  /// **'جاهز للدفعة اللي بعدها.'**
  String get moneyCountReady;

  /// No description provided for @moneyCountTotal.
  ///
  /// In ar, this message translates to:
  /// **'المجموع لحد دلوقتي {amount} جنيه.'**
  String moneyCountTotal(String amount);

  /// No description provided for @moneyCountFinished.
  ///
  /// In ar, this message translates to:
  /// **'العدّ خلص. المجموع {amount} جنيه.'**
  String moneyCountFinished(String amount);

  /// No description provided for @moneyCountAdded.
  ///
  /// In ar, this message translates to:
  /// **'{notes} {total} {next}'**
  String moneyCountAdded(String notes, String total, String next);

  /// قراءة النص حرفيا من صورة واحدة بطلب المستخدم
  ///
  /// In ar, this message translates to:
  /// **'اقرأ المكتوب'**
  String get ocrReadButton;

  /// عدم السماح بالإرسال من صفحة الخصوصية
  ///
  /// In ar, this message translates to:
  /// **'قراءة المكتوب محتاجة موافقتك على إرسال الصورة للتحليل من صفحة الخصوصية.'**
  String get ocrNeedsConsent;

  /// لا توجد لقطة صالحة للقراءة
  ///
  /// In ar, this message translates to:
  /// **'الكاميرا مش جاهزة. جرّب تاني.'**
  String get ocrNoFrame;

  /// أثناء OCR بعد الضغطة
  ///
  /// In ar, this message translates to:
  /// **'بقرأ المكتوب.'**
  String get ocrWorking;

  /// لم يُكتشف نص في الصورة
  ///
  /// In ar, this message translates to:
  /// **'مش قادر أقرا كلام واضح في الصورة. قرّب المكتوب وثبّت الموبايل.'**
  String get ocrEmpty;

  /// قراءة حرفية مع تنبيه واضح قبل أي نص مستخرج
  ///
  /// In ar, this message translates to:
  /// **'القراءة الآلية ممكن تغلط. اتأكد من الأصل قبل ما تعتمد على جرعة أو تعليمات دوا. النص المقروء: {text}'**
  String ocrTranscription(String text);

  /// فشل خدمة OCR
  ///
  /// In ar, this message translates to:
  /// **'خدمة القراءة مش متاحة دلوقتي. جرّب تاني.'**
  String get ocrUnavailable;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'قول فكرني آخد الدوا الساعة تسعة بالليل كل يوم'**
  String get voicePrompt;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'الصوت مش متاح. اكتب الأمر في الخانة اللي تحت.'**
  String get voiceUnavailable;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'التعرف على الكلام بالمصري من غير نت مش متاح دلوقتي. لو موبايلك بيدعم تنزيل اللغة، نزّلها من الإعدادات. وتقدر تكتب الأمر هنا.'**
  String get voiceLanguageMissing;

  /// Fallback after microphone permission is denied.
  ///
  /// In ar, this message translates to:
  /// **'إذن المايك مقفول. تقدر تفتحه من إعدادات التطبيق أو تكتب الأمر هنا.'**
  String get voiceMicrophoneDenied;

  /// Fallback when the offline Arabic recognizer hears no match.
  ///
  /// In ar, this message translates to:
  /// **'الكلام ماوصلش بوضوح. جرّب تاني أو اكتب الأمر هنا.'**
  String get voiceNoMatch;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'سامعك'**
  String get voiceListening;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'التعرف على الكلام مش متاح على الجهاز ده. تقدر تكتب الأمر.'**
  String get voiceRecognizerUnavailable;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'مفهمتش الطلب. قول «ساعدني» عشان تعرف الأوامر، أو قول مثلاً «فكرني آخد الدوا الساعة تسعة بالليل كل يوم».'**
  String get voiceInvalid;

  /// Current device time, read on request without internet.
  ///
  /// In ar, this message translates to:
  /// **'الساعة دلوقتي {time}.'**
  String voiceCurrentTime(String time);

  /// Examples of supported assistant commands and where to use the camera.
  ///
  /// In ar, this message translates to:
  /// **'ممكن تقول «الساعة كام؟» أو «عندي إيه النهارده؟»، وتضيف أو تعدّل أو تمسح تذكير. قول «كرّر» لو عايز تسمع آخر رد. وللفلوس أو قراية النص بالكاميرا، افتح «شوف».'**
  String get voiceHelp;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'التذكير اتحفظ، بس محتاج تفتح أذونات التذكيرات من الإعدادات عشان يرن.'**
  String get voiceMissingPermissions;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'تمام. حفظت التذكير.'**
  String get voiceSaved;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'الحفظ ماكملش. جرّب تاني.'**
  String get voiceSaveFailed;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'اتلغى الأمر.'**
  String get voiceCanceled;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'اكتب الأمر لو المايك مش متاح'**
  String get voiceInputLabel;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'اتكلم دلوقتي'**
  String get voiceMicButton;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'افهم الأمر المكتوب'**
  String get voiceParseButton;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'تمام، احفظ التذكير'**
  String get voiceConfirmButton;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء'**
  String get voiceCancelButton;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'الصبح'**
  String get voiceAm;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'بالليل'**
  String get voicePm;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'كل يوم'**
  String get voiceDaily;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'مرة واحدة'**
  String get voiceOnce;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'هفكرك {name} الساعة {time} {period}، {repeat}. تمام؟'**
  String voiceConfirmation(
    String name,
    String time,
    String period,
    String repeat,
  );

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'لقطة الكاميرا غير صالحة.'**
  String get ocrInvalid;

  /// User-facing Egyptian Arabic copy for speech/OCR.
  ///
  /// In ar, this message translates to:
  /// **'الصورة كبيرة. قرّب الحاجة المكتوبة شوية.'**
  String get ocrTooLarge;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'عندك {count} مواعيد النهارده.'**
  String voiceTodayTitle(String count);

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'فيه مواعيد تانية، افتح تذكيراتي عشان تسمعهم كلهم.'**
  String get voiceTodayMany;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'لسه ما قلتش حاجة.'**
  String get voiceNothingToRepeat;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'أمسح تذكير {name}؟'**
  String voiceDeleteConfirm(String name);

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'أغيّر ميعاد تذكير {name} إلى {time}؟'**
  String voiceEditConfirm(String name, String time);

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'مش لاقي تذكير باسم {name}.'**
  String voiceNotFound(String name);

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'لقيت أكتر من تذكير شبه الاسم ده. افتح تذكيراتي عشان تحدد واحد.'**
  String get voiceAmbiguous;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'قول مثلًا: غيّر ميعاد دوا الضغط الساعة تسعة بالليل.'**
  String get voiceEditInvalid;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'تمام، غيّرت ميعاد التذكير.'**
  String get voiceUpdated;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'أيوه، امسح'**
  String get voiceConfirmDeleteButton;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'أيوه، غيّر'**
  String get voiceConfirmEditButton;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'هتكلم أبطأ.'**
  String get voiceSlowerSaved;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'هتكلم أسرع.'**
  String get voiceFasterSaved;

  /// Local Egyptian voice command feedback.
  ///
  /// In ar, this message translates to:
  /// **'مش قادر أغيّر سرعة الكلام دلوقتي.'**
  String get voiceCannotChangeSpeed;

  /// Parser prefix for changing reminder times in local voice commands.
  ///
  /// In ar, this message translates to:
  /// **'فكرني'**
  String get voiceReminderPrefix;

  /// On-device fixed-vocabulary object detection, not safe-navigation guidance.
  ///
  /// In ar, this message translates to:
  /// **'إيه قدامي؟'**
  String get sceneButton;

  /// On-device fixed-vocabulary object detection, not safe-navigation guidance.
  ///
  /// In ar, this message translates to:
  /// **'بحاول أتعرف على الحاجات اللي قدامي.'**
  String get sceneWorking;

  /// On-device fixed-vocabulary object detection, not safe-navigation guidance.
  ///
  /// In ar, this message translates to:
  /// **'مش متأكد من وجود حاجة واضحة. ثبت الموبايل وجرّب تاني.'**
  String get sceneEmpty;

  /// On-device fixed-vocabulary object detection, not safe-navigation guidance.
  ///
  /// In ar, this message translates to:
  /// **'التعرف على الحاجات مش متاح على الجهاز ده.'**
  String get sceneUnavailable;

  /// On-device fixed-vocabulary object detection, not safe-navigation guidance.
  ///
  /// In ar, this message translates to:
  /// **'شايف: {objects}. الوصف ده مش كفاية للاعتماد عليه في الحركة.'**
  String sceneObjects(String objects);

  /// No description provided for @sceneSeparator.
  ///
  /// In ar, this message translates to:
  /// **'، '**
  String get sceneSeparator;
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
