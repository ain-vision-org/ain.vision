import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show TimeOfDay;

/// شاشات التطبيق (docs/analysis/05-architecture.md جزء 7.1، قرار 25).
enum AinPage {
  /// زرارين «شوف» و«اتكلم» + الشريط اللي تحت.
  home,

  /// الكاميرا مالية الشاشة + الفلوس + «وقّف». **الشاشة الوحيدة اللي الكاميرا بتفتح فيها.**
  see,

  /// المساعد بالكلام، من غير كاميرا: كلمة واحدة + «اقفل».
  talk,

  /// قايمة تذكيرات النهارده.
  reminders,

  /// الإعدادات وجزء «للعيلة».
  settings,

  /// أول تشغيل: 3 خطوات.
  onboarding,

  /// صفحة التذكير الكاملة (زي المنبّه).
  reminderAlert,

  /// إضافة تذكير بالضغط، من جزء «للعيلة» في الإعدادات (T13).
  addReminder,

  /// كل التذكيرات للتعديل أو المسح، من «للعيلة» (T14).
  manageReminders,

  /// تعديل تذكير واحد أو مسحه (T14).
  editReminder,

  /// الخصوصية من «للعيلة» (T15).
  privacy,
}

/// الشاشات اللي في الشريط اللي تحت.
enum AinTab { home, reminders, settings }

/// خطوات أول تشغيل (UC-01).
enum OnboardingStep { consent, voice, permissions }

/// تذكير جه ميعاده، بيظهر في صفحة التذكير.
@immutable
class ReminderAlert {
  const ReminderAlert({required this.name, required this.time, this.id});

  /// رقم التذكير المحفوظ (عشان «خدته» و«فكّرني بعد ربع ساعة»).
  final int? id;
  final String name;
  final TimeOfDay time;
}

/// أول شاشة لما التطبيق يفتح: أول تشغيل لحد ما يخلص مرة (UC-01)، وبعد كده الرئيسية.
AinPage firstPage({required bool onboarded}) => onboarded ? AinPage.home : AinPage.onboarding;

/// منطق التنقّل بين الشاشات، منفصل عن الشاشة والكاميرا عشان يتختبر لوحده.
class AppNav extends ChangeNotifier {
  AppNav({AinPage start = AinPage.home}) : _page = start;

  AinPage _page;
  AinPage get page => _page;

  /// الكاميرا مسموح تفتح في «شوف» بس (قرار 25، 09-data-privacy 12.4).
  bool get cameraAllowed => _page == AinPage.see;

  /// الشريط اللي تحت ظاهر في الرئيسية وتذكيراتي والإعدادات بس.
  bool get showsBottomBar => tab != null;

  AinTab? get tab => switch (_page) {
    AinPage.home => AinTab.home,
    AinPage.reminders => AinTab.reminders,
    AinPage.settings => AinTab.settings,
    _ => null,
  };

  OnboardingStep _step = OnboardingStep.consent;
  OnboardingStep get onboardingStep => _step;

  /// أول تشغيل اتفتح منين (عشان يرجع له): الإعدادات، أو الرئيسية.
  AinPage _afterOnboarding = AinPage.home;

  ReminderAlert? _alert;
  ReminderAlert? get alert => _alert;

  /// كان فين قبل صفحة التذكير (عشان يرجع له).
  AinPage _beforeAlert = AinPage.home;

  void openSee() => _go(AinPage.see);

  void openTalk() => _go(AinPage.talk);

  void openTab(AinTab tab) => _go(switch (tab) {
    AinTab.home => AinPage.home,
    AinTab.reminders => AinPage.reminders,
    AinTab.settings => AinPage.settings,
  });

  /// «وقّف» في «شوف» و«اقفل» في «اتكلم»: يرجع للرئيسية.
  void goHome() => _go(AinPage.home);

  /// «إضافة تذكير» من جزء «للعيلة»، والرجوع منها للإعدادات.
  void openAddReminder() => _go(AinPage.addReminder);

  /// «الخصوصية» من «للعيلة».
  void openPrivacy() => _go(AinPage.privacy);

  /// «تعديل أو مسح تذكير» من «للعيلة».
  void openManageReminders() => _go(AinPage.manageReminders);

  /// التذكير اللي بيتعدّل دلوقتي.
  int? get editingId => _editingId;
  int? _editingId;

  void openEditReminder(int id) {
    if (_page == AinPage.reminderAlert) return;
    _editingId = id;
    _go(AinPage.editReminder);
  }

  /// «أول تشغيل» من جزء «للعيلة» (وفي T15: أول مرة التطبيق يفتح).
  void startOnboarding() {
    if (_page == AinPage.reminderAlert) return;
    _afterOnboarding = _page == AinPage.settings ? AinPage.settings : AinPage.home;
    _step = OnboardingStep.consent;
    _go(AinPage.onboarding);
  }

  /// الخطوة اللي بعدها، وبعد آخر خطوة يروح للرئيسية.
  void nextOnboardingStep() {
    if (_page != AinPage.onboarding) return;
    final next = _step.index + 1;
    if (next < OnboardingStep.values.length) {
      _step = OnboardingStep.values[next];
      notifyListeners();
    } else {
      _step = OnboardingStep.consent;
      _go(AinPage.home);
    }
  }

  /// تذكير جه ميعاده: صفحة التذكير فوق أي شاشة (الأولويات: تذكير > فلوس).
  void showReminder(ReminderAlert alert) {
    if (_page != AinPage.reminderAlert) _beforeAlert = _page;
    _alert = alert;
    _page = AinPage.reminderAlert;
    notifyListeners();
  }

  /// «خدته» أو «فكّرني بعد ربع ساعة»: يرجع للي كان فيه.
  void closeReminder() {
    if (_page != AinPage.reminderAlert) return;
    _alert = null;
    _page = _beforeAlert;
    notifyListeners();
  }

  /// زرار الرجوع في الموبايل. بيرجّع false لو الرجوع يقفل التطبيق (من الرئيسية).
  bool back() {
    switch (_page) {
      case AinPage.home:
        return false;
      case AinPage.see:
      case AinPage.talk:
      case AinPage.reminders:
      case AinPage.settings:
        goHome();
      case AinPage.addReminder:
      case AinPage.manageReminders:
      case AinPage.privacy:
        _go(AinPage.settings);
      case AinPage.editReminder:
        _go(AinPage.manageReminders);
      case AinPage.onboarding:
        if (_step.index > 0) {
          _step = OnboardingStep.values[_step.index - 1];
          notifyListeners();
        } else {
          _go(_afterOnboarding);
        }
      case AinPage.reminderAlert:
        // زي المنبّه: لازم يختار «خدته» أو «فكّرني بعد ربع ساعة».
        break;
    }
    return true;
  }

  void _go(AinPage page) {
    // صفحة التذكير مابتتقفلش غير بزراريرها (closeReminder).
    if (_page == AinPage.reminderAlert) return;
    if (page == _page) return;
    _page = page;
    notifyListeners();
  }
}
