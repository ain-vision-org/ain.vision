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

  @override
  String get money5 => 'دي خمسة جنيه';

  @override
  String get money10 => 'دي عشرة جنيه';

  @override
  String get money20 => 'دي عشرين جنيه';

  @override
  String get money50 => 'دي خمسين جنيه';

  @override
  String get money100 => 'دي مية جنيه';

  @override
  String get money200 => 'دي ميتين جنيه';

  @override
  String get moneyUnsureCloser => 'مش متأكد، قرّب الورقة';

  @override
  String get moneyUnsureTip => 'مش متأكد. نوّر شوية أو اقلب الورقة';

  @override
  String get moneyModelFailed =>
      'موديل الفلوس مااشتغلش. اقفل التطبيق وافتحه تاني.';

  @override
  String get arabicVoiceMissing =>
      'الصوت العربي مش متاح على الموبايل ده، فالكلام هيظهر مكتوب على الشاشة. نزّل الصوت العربي من إعدادات الموبايل.';

  @override
  String get seeButton => 'شوف';

  @override
  String get talkButton => 'اتكلم';

  @override
  String get tabHome => 'الرئيسية';

  @override
  String get tabReminders => 'تذكيراتي';

  @override
  String get tabSettings => 'الإعدادات';

  @override
  String get stopButton => 'وقّف';

  @override
  String get closeButton => 'اقفل';

  @override
  String get talkNotReady => 'قريبًا';

  @override
  String get remindersEmpty => 'مفيش مواعيد النهارده';

  @override
  String get settingsSpeed => 'سرعة الكلام';

  @override
  String get speedNormal => 'عادي';

  @override
  String get settingsVoice => 'الصوت';

  @override
  String get voicePhone => 'صوت الموبايل';

  @override
  String get familySection => 'للعيلة';

  @override
  String get familyAddReminder => 'إضافة تذكير';

  @override
  String get familyPrivacy => 'الخصوصية';

  @override
  String get familyOnboarding => 'أول تشغيل';

  @override
  String get onboardingConsentTitle => 'الموافقة';

  @override
  String get onboardingConsentText =>
      'لما تدوس «اقرأ المكتوب»، التطبيق ممكن يبعت لقطة واحدة لسيرفر القراءة. الصورة والنص مابيتخزنوش عندنا. توافق على إرسال اللقطة لما تطلب القراءة؟';

  @override
  String get onboardingVoiceTitle => 'الصوت';

  @override
  String get onboardingPermissionsTitle => 'الأذونات';

  @override
  String get agreeButton => 'موافق';

  @override
  String get nextButton => 'التالي';

  @override
  String get doneButton => 'خلصت';

  @override
  String get reminderTaken => 'خدته';

  @override
  String get reminderSnooze => 'فكّرني بعد ربع ساعة';

  @override
  String moneyScene(String bills, String total) {
    return 'قدامك $bills، مجموعهم $total جنيه';
  }

  @override
  String moneyGroup(String bills, String value) {
    return '$bills ب$value';
  }

  @override
  String andJoin(String first, String second) {
    return '$first و$second';
  }

  @override
  String get moneyUnsureOtherCloser =>
      'فيه ورقة تانية مش متأكد منها، قرّبها لوحدها';

  @override
  String get moneyUnsureOtherTip =>
      'فيه ورقة تانية مش متأكد منها. نوّر شوية أو اقلبها';

  @override
  String get moneyNothing => 'مش شايف فلوس قدامي';

  @override
  String get seeRepeatHint => 'دوس عشان أعيد اللي قدامك';

  @override
  String get billOne => 'ورقة';

  @override
  String get billTwo => 'ورقتين';

  @override
  String billsFew(String count) {
    return '$count ورقات';
  }

  @override
  String billsMany(String count) {
    return '$count ورقة';
  }

  @override
  String get count3 => 'تلات';

  @override
  String get count4 => 'أربع';

  @override
  String get count5 => 'خمس';

  @override
  String get count6 => 'ست';

  @override
  String get count7 => 'سبع';

  @override
  String get count8 => 'تمن';

  @override
  String get count9 => 'تسع';

  @override
  String get count10 => 'عشر';

  @override
  String get num0 => 'صفر';

  @override
  String get num1 => 'واحد';

  @override
  String get num2 => 'اتنين';

  @override
  String get num3 => 'تلاتة';

  @override
  String get num4 => 'أربعة';

  @override
  String get num5 => 'خمسة';

  @override
  String get num6 => 'ستة';

  @override
  String get num7 => 'سبعة';

  @override
  String get num8 => 'تمانية';

  @override
  String get num9 => 'تسعة';

  @override
  String get num10 => 'عشرة';

  @override
  String get num11 => 'حداشر';

  @override
  String get num12 => 'اتناشر';

  @override
  String get num13 => 'تلاتاشر';

  @override
  String get num14 => 'أربعتاشر';

  @override
  String get num15 => 'خمستاشر';

  @override
  String get num16 => 'ستاشر';

  @override
  String get num17 => 'سبعتاشر';

  @override
  String get num18 => 'تمنتاشر';

  @override
  String get num19 => 'تسعتاشر';

  @override
  String get num20 => 'عشرين';

  @override
  String get num30 => 'تلاتين';

  @override
  String get num40 => 'أربعين';

  @override
  String get num50 => 'خمسين';

  @override
  String get num60 => 'ستين';

  @override
  String get num70 => 'سبعين';

  @override
  String get num80 => 'تمانين';

  @override
  String get num90 => 'تسعين';

  @override
  String get num100 => 'مية';

  @override
  String get num200 => 'ميتين';

  @override
  String get num300 => 'تلتمية';

  @override
  String get num400 => 'ربعمية';

  @override
  String get num500 => 'خمسمية';

  @override
  String get num600 => 'ستمية';

  @override
  String get num700 => 'سبعمية';

  @override
  String get num800 => 'تمنمية';

  @override
  String get num900 => 'تسعمية';

  @override
  String get numThousand => 'ألف';

  @override
  String get numTwoThousand => 'ألفين';

  @override
  String numThousandsFew(String count) {
    return '$count آلاف';
  }

  @override
  String numThousandsMany(String count) {
    return '$count ألف';
  }

  @override
  String get diagTitle => 'تشخيص (نسخة التجربة بس)';

  @override
  String diagTimes(
    String prepare,
    String model,
    String logic,
    String speech,
    String gap,
  ) {
    return 'تجهيز $prepare · موديل $model · منطق $logic · صوت $speech · بين اللقطات $gap (مللي ثانية)';
  }

  @override
  String diagBackend(String backend, String threads) {
    return '$backend · $threads threads';
  }

  @override
  String get diagGpuFailed => 'الـ GPU مااشتغلش، رجعنا CPU';

  @override
  String get diagTryGpu => 'جرّب GPU';

  @override
  String get diagUseCpu => 'ارجع CPU';

  @override
  String diagQuiet(String reason) {
    return 'السبب: $reason';
  }

  @override
  String diagBill(
    String id,
    String label,
    String confidence,
    String average,
    String frames,
    String needed,
  ) {
    return '#$id $label $confidence · متوسط $average ($frames/$needed)';
  }

  @override
  String get diagQuietSpoke => 'اتكلم';

  @override
  String get diagQuietNoBills => 'مفيش ورق فوق حد الدوشة';

  @override
  String get diagQuietNotMoney => 'مش فلوس مصرية';

  @override
  String get diagQuietCollecting => 'بيجمّع لقطات';

  @override
  String get diagQuietSettling => 'مستني باقي الورق';

  @override
  String get diagQuietAlreadySaid => 'اتقالت ومفيش تغيير';

  @override
  String get diagQuietCooldown => 'نفس المشهد اتقال من شوية';

  @override
  String get diagQuietUnsureHold => 'مستني قبل «مش متأكد»';

  @override
  String get diagQuietUnsureRepeat => '«مش متأكد» اتقالت من شوية';

  @override
  String reminderNow(String name) {
    return 'ميعاد $name';
  }

  @override
  String get addReminderTitle => 'تذكير جديد';

  @override
  String get reminderNameLabel => 'اسم التذكير';

  @override
  String get reminderPresetPressure => 'دوا الضغط';

  @override
  String get reminderPresetSugar => 'دوا السكر';

  @override
  String get reminderPresetDoctor => 'ميعاد الدكتور';

  @override
  String get reminderTimeLabel => 'الميعاد';

  @override
  String get reminderRepeatLabel => 'التكرار';

  @override
  String get repeatOnce => 'مرة واحدة';

  @override
  String get repeatDaily => 'كل يوم';

  @override
  String get saveButton => 'احفظ';

  @override
  String get reminderNameMissing =>
      'اكتب اسم التذكير أو اختار واحد من اللي فوق';

  @override
  String get reminderSaved => 'اتحفظ التذكير';

  @override
  String get notificationsDenied =>
      'إذن الإشعارات مقفول، فالتذكيرات مش هترن. دوس الزرار، وبعدين الإشعارات، واسمح بيها.';

  @override
  String get exactAlarmsDenied =>
      'إذن المنبّهات مقفول، فالتذكير ممكن يتأخر شوية. دوس الزرار واسمح بالمنبّهات والتذكيرات.';

  @override
  String get reminderChannelName => 'التذكيرات';

  @override
  String reminderUpcoming(String name, String time, String now, String left) {
    return 'ميعاد $name الساعة $time. الساعة دلوقتي $now، فاضل $left';
  }

  @override
  String reminderPassed(String name, String time, String ago) {
    return 'ميعاد $name كان الساعة $time، وعدّى من $ago';
  }

  @override
  String clockTime(String time, String period) {
    return '$time $period';
  }

  @override
  String get periodMorning => 'الصبح';

  @override
  String get periodNoon => 'الضهر';

  @override
  String get periodAfternoon => 'العصر';

  @override
  String get periodNight => 'بالليل';

  @override
  String durationMinutes(String m) {
    return '$m دقيقة';
  }

  @override
  String durationHours(String h) {
    return '$h ساعة';
  }

  @override
  String durationHoursMinutes(String h, String m) {
    return '$h ساعة و$m دقيقة';
  }

  @override
  String get familyManageReminders => 'تعديل أو مسح تذكير';

  @override
  String get manageRemindersTitle => 'التذكيرات';

  @override
  String get noReminders => 'مفيش تذكيرات';

  @override
  String get editReminderTitle => 'تعديل التذكير';

  @override
  String get deleteButton => 'امسح';

  @override
  String deleteConfirm(String name) {
    return 'أمسح تذكير $name؟';
  }

  @override
  String get confirmDeleteYes => 'أيوه، امسح';

  @override
  String get confirmDeleteNo => 'لأ';

  @override
  String get reminderDeleted => 'اتمسح التذكير';

  @override
  String reminderDetails(String time, String repeat) {
    return '$time، $repeat';
  }

  @override
  String reminderDetailsOff(String time, String repeat) {
    return '$time، $repeat، مقفول';
  }

  @override
  String get privacyText =>
      'الفلوس والتذكيرات على الموبايل. لو وافقت هنا ودست «اقرأ المكتوب»، التطبيق بيبعت لقطة واحدة لسيرفر القراءة. الصورة والنص مابيتخزنوش عندنا. المايك بيفتح لما تدوس زر المايك، والتعرف على الكلام بيتم على الموبايل. لو مش متاح، تقدر تكتب الأمر. التطبيق مابيكشفش الفلوس المزوّرة.';

  @override
  String get disagreeButton => 'مش موافق';

  @override
  String get consentRefusedNote =>
      'الفلوس والتذكيرات والأوامر المحلية لسه شغالة. تقدر تفعّل قراءة الصور من «للعيلة».';

  @override
  String get voiceSample => 'أهلًا، أنا عين. ده صوتي.';

  @override
  String voiceNumber(String n) {
    return 'صوت $n';
  }

  @override
  String get speedFaster => 'أسرع';

  @override
  String get speedSlower => 'أبطأ';

  @override
  String get permissionCameraRow => 'الكاميرا';

  @override
  String get permissionNotificationsRow => 'الإشعارات والتذكيرات';

  @override
  String get permissionFullScreenRow => 'صفحة التذكير الكاملة';

  @override
  String get permissionAllowed => 'مسموح';

  @override
  String get permissionNotYet => 'دوس عشان تسمح';

  @override
  String get onboardingIntro =>
      'دوس شوف عشان الفلوس واللي قدامك، واتكلم عشان المساعد';

  @override
  String get consentAgreed => 'موافق';

  @override
  String get consentRefused => 'مش موافق';

  @override
  String get consentRow => 'الموافقة';

  @override
  String get qualityDark => 'النور ضعيف، أشغّل الكشاف؟';

  @override
  String get qualityCovered => 'الكاميرا متغطية';

  @override
  String get qualityBlurry => 'ثبّت الموبايل';

  @override
  String get qualityMoveLeft => 'حرّك الموبايل شوية لشمال';

  @override
  String get qualityMoveRight => 'حرّك الموبايل شوية ليمين';

  @override
  String get qualityMoveUp => 'حرّك الموبايل شوية لفوق';

  @override
  String get qualityMoveDown => 'حرّك الموبايل شوية لتحت';

  @override
  String get qualityMoveBack => 'بعّد الموبايل شوية';

  @override
  String get moneyCountButton => 'معايا كام؟';

  @override
  String get moneyCountEndButton => 'خلّص العدّ';

  @override
  String get moneyCountResetButton => 'صفّر العدّ';

  @override
  String get moneyCountStart =>
      'بدأنا العدّ من صفر. ورّيني الورق اللي عايز تجمعه، وبعد ما تسمع المجموع شيل كل الورق قبل المجموعة اللي بعدها.';

  @override
  String get moneyCountRepeatHint => 'اضغط عشان تسمع مجموع العدّ.';

  @override
  String get moneyCountClear =>
      'شيل كل الورق من قدام الكاميرا قبل الدفعة اللي بعدها.';

  @override
  String get moneyCountReady => 'جاهز للدفعة اللي بعدها.';

  @override
  String moneyCountTotal(String amount) {
    return 'المجموع لحد دلوقتي $amount جنيه.';
  }

  @override
  String moneyCountFinished(String amount) {
    return 'العدّ خلص. المجموع $amount جنيه.';
  }

  @override
  String moneyCountAdded(String notes, String total, String next) {
    return '$notes $total $next';
  }

  @override
  String get ocrReadButton => 'اقرأ المكتوب';

  @override
  String get ocrNeedsConsent =>
      'قراءة المكتوب محتاجة موافقتك على إرسال الصورة للتحليل من صفحة الخصوصية.';

  @override
  String get ocrNoFrame => 'الكاميرا مش جاهزة. جرّب تاني.';

  @override
  String get ocrWorking => 'بقرأ المكتوب.';

  @override
  String get ocrEmpty =>
      'مش قادر أقرا كلام واضح في الصورة. قرّب المكتوب وثبّت الموبايل.';

  @override
  String ocrTranscription(String text) {
    return 'القراءة الآلية ممكن تغلط. اتأكد من الأصل قبل ما تعتمد على جرعة أو تعليمات دوا. النص المقروء: $text';
  }

  @override
  String get ocrUnavailable => 'خدمة القراءة مش متاحة دلوقتي. جرّب تاني.';

  @override
  String get voicePrompt => 'قول فكرني آخد الدوا الساعة تسعة بالليل كل يوم';

  @override
  String get voiceUnavailable =>
      'الصوت مش متاح. اكتب الأمر في الخانة اللي تحت.';

  @override
  String get voiceLanguageMissing =>
      'التعرف على الكلام بالمصري من غير نت مش متاح دلوقتي. لو موبايلك بيدعم تنزيل اللغة، نزّلها من الإعدادات. وتقدر تكتب الأمر هنا.';

  @override
  String get voiceMicrophoneDenied =>
      'إذن المايك مقفول. تقدر تفتحه من إعدادات التطبيق أو تكتب الأمر هنا.';

  @override
  String get voiceNoMatch =>
      'الكلام ماوصلش بوضوح. جرّب تاني أو اكتب الأمر هنا.';

  @override
  String get voiceListening => 'سامعك';

  @override
  String get voiceRecognizerUnavailable =>
      'التعرف على الكلام مش متاح على الجهاز ده. تقدر تكتب الأمر.';

  @override
  String get voiceInvalid =>
      'مفهمتش الطلب. قول «ساعدني» عشان تعرف الأوامر، أو قول مثلاً «فكرني آخد الدوا الساعة تسعة بالليل كل يوم».';

  @override
  String voiceCurrentTime(String time) {
    return 'الساعة دلوقتي $time.';
  }

  @override
  String get voiceHelp =>
      'ممكن تقول «الساعة كام؟» أو «عندي إيه النهارده؟»، وتضيف أو تعدّل أو تمسح تذكير. قول «كرّر» لو عايز تسمع آخر رد. وللفلوس أو قراية النص بالكاميرا، افتح «شوف».';

  @override
  String get voiceMissingPermissions =>
      'التذكير اتحفظ، بس محتاج تفتح أذونات التذكيرات من الإعدادات عشان يرن.';

  @override
  String get voiceSaved => 'تمام. حفظت التذكير.';

  @override
  String get voiceSaveFailed => 'الحفظ ماكملش. جرّب تاني.';

  @override
  String get voiceCanceled => 'اتلغى الأمر.';

  @override
  String get voiceInputLabel => 'اكتب الأمر لو المايك مش متاح';

  @override
  String get voiceMicButton => 'اتكلم دلوقتي';

  @override
  String get voiceParseButton => 'افهم الأمر المكتوب';

  @override
  String get voiceConfirmButton => 'تمام، احفظ التذكير';

  @override
  String get voiceCancelButton => 'إلغاء';

  @override
  String get voiceAm => 'الصبح';

  @override
  String get voicePm => 'بالليل';

  @override
  String get voiceDaily => 'كل يوم';

  @override
  String get voiceOnce => 'مرة واحدة';

  @override
  String voiceConfirmation(
    String name,
    String time,
    String period,
    String repeat,
  ) {
    return 'هفكرك $name الساعة $time $period، $repeat. تمام؟';
  }

  @override
  String get ocrInvalid => 'لقطة الكاميرا غير صالحة.';

  @override
  String get ocrTooLarge => 'الصورة كبيرة. قرّب الحاجة المكتوبة شوية.';

  @override
  String voiceTodayTitle(String count) {
    return 'عندك $count مواعيد النهارده.';
  }

  @override
  String get voiceTodayMany =>
      'فيه مواعيد تانية، افتح تذكيراتي عشان تسمعهم كلهم.';

  @override
  String get voiceNothingToRepeat => 'لسه ما قلتش حاجة.';

  @override
  String voiceDeleteConfirm(String name) {
    return 'أمسح تذكير $name؟';
  }

  @override
  String voiceEditConfirm(String name, String time) {
    return 'أغيّر ميعاد تذكير $name إلى $time؟';
  }

  @override
  String voiceNotFound(String name) {
    return 'مش لاقي تذكير باسم $name.';
  }

  @override
  String get voiceAmbiguous =>
      'لقيت أكتر من تذكير شبه الاسم ده. افتح تذكيراتي عشان تحدد واحد.';

  @override
  String get voiceEditInvalid =>
      'قول مثلًا: غيّر ميعاد دوا الضغط الساعة تسعة بالليل.';

  @override
  String get voiceUpdated => 'تمام، غيّرت ميعاد التذكير.';

  @override
  String get voiceConfirmDeleteButton => 'أيوه، امسح';

  @override
  String get voiceConfirmEditButton => 'أيوه، غيّر';

  @override
  String get voiceSlowerSaved => 'هتكلم أبطأ.';

  @override
  String get voiceFasterSaved => 'هتكلم أسرع.';

  @override
  String get voiceCannotChangeSpeed => 'مش قادر أغيّر سرعة الكلام دلوقتي.';

  @override
  String get voiceReminderPrefix => 'فكرني';

  @override
  String get sceneButton => 'إيه قدامي؟';

  @override
  String get sceneWorking => 'بحاول أتعرف على الحاجات اللي قدامي.';

  @override
  String get sceneEmpty =>
      'مش متأكد من وجود حاجة واضحة. ثبت الموبايل وجرّب تاني.';

  @override
  String get sceneUnavailable => 'التعرف على الحاجات مش متاح على الجهاز ده.';

  @override
  String sceneObjects(String objects) {
    return 'شايف: $objects. الوصف ده مش كفاية للاعتماد عليه في الحركة.';
  }

  @override
  String get sceneSeparator => '، ';
}
