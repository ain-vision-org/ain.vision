import 'package:ain/navigation/app_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const alert = ReminderAlert(name: 'دوا الضغط', time: TimeOfDay(hour: 21, minute: 0));
  late AppNav nav;

  setUp(() => nav = AppNav());
  tearDown(() => nav.dispose());

  test('بيبدأ في الرئيسية، والشريط ظاهر، والكاميرا ممنوعة', () {
    expect(nav.page, AinPage.home);
    expect(nav.tab, AinTab.home);
    expect(nav.showsBottomBar, isTrue);
    expect(nav.cameraAllowed, isFalse);
  });

  test('الكاميرا مسموحة في «شوف» بس', () {
    for (final open in <void Function()>[
      nav.openTalk,
      () => nav.openTab(AinTab.reminders),
      () => nav.openTab(AinTab.settings),
      nav.startOnboarding,
      () => nav.showReminder(alert),
    ]) {
      open();
      expect(nav.cameraAllowed, isFalse, reason: '${nav.page}');
      nav.closeReminder();
      nav.goHome();
    }
    nav.openSee();
    expect(nav.page, AinPage.see);
    expect(nav.cameraAllowed, isTrue);
    expect(nav.showsBottomBar, isFalse);
  });

  test('«وقّف» و«اقفل» بيرجّعوا للرئيسية', () {
    nav.openSee();
    nav.goHome();
    expect(nav.page, AinPage.home);
    nav.openTalk();
    expect(nav.showsBottomBar, isFalse);
    nav.goHome();
    expect(nav.page, AinPage.home);
  });

  test('الشريط اللي تحت', () {
    nav.openTab(AinTab.reminders);
    expect(nav.page, AinPage.reminders);
    expect(nav.tab, AinTab.reminders);
    nav.openTab(AinTab.settings);
    expect(nav.page, AinPage.settings);
    nav.openTab(AinTab.home);
    expect(nav.page, AinPage.home);
  });

  test('زرار الرجوع: من أي شاشة للرئيسية، ومن الرئيسية بيقفل التطبيق', () {
    expect(nav.back(), isFalse);
    for (final open in <void Function()>[nav.openSee, nav.openTalk, () => nav.openTab(AinTab.settings)]) {
      open();
      expect(nav.back(), isTrue);
      expect(nav.page, AinPage.home);
    }
  });

  test('أول تشغيل: 3 خطوات بالترتيب، وبعدها الرئيسية', () {
    nav.openTab(AinTab.settings);
    nav.startOnboarding();
    expect(nav.page, AinPage.onboarding);
    expect(nav.onboardingStep, OnboardingStep.consent);
    nav.nextOnboardingStep();
    expect(nav.onboardingStep, OnboardingStep.voice);
    nav.nextOnboardingStep();
    expect(nav.onboardingStep, OnboardingStep.permissions);
    nav.nextOnboardingStep();
    expect(nav.page, AinPage.home);
    expect(nav.onboardingStep, OnboardingStep.consent);
  });

  test('أول تشغيل: الرجوع بيرجع خطوة، ومن أول خطوة للإعدادات', () {
    nav.openTab(AinTab.settings);
    nav.startOnboarding();
    nav.nextOnboardingStep();
    expect(nav.back(), isTrue);
    expect(nav.onboardingStep, OnboardingStep.consent);
    expect(nav.back(), isTrue);
    expect(nav.page, AinPage.settings);
  });

  test('صفحة التذكير فوق «شوف»: الكاميرا تقفل، وبعد «خدته» يرجع لـ«شوف»', () {
    nav.openSee();
    nav.showReminder(alert);
    expect(nav.page, AinPage.reminderAlert);
    expect(nav.alert, alert);
    expect(nav.cameraAllowed, isFalse);
    nav.closeReminder();
    expect(nav.page, AinPage.see);
    expect(nav.alert, isNull);
  });

  test('صفحة التذكير مابتتقفلش غير بزراريرها', () {
    nav.openTalk();
    nav.showReminder(alert);
    expect(nav.back(), isTrue);
    nav.goHome();
    nav.openSee();
    nav.openTab(AinTab.settings);
    nav.startOnboarding();
    expect(nav.page, AinPage.reminderAlert);
    nav.closeReminder();
    expect(nav.page, AinPage.talk);
  });

  test('تذكير تاني وصفحة التذكير مفتوحة: بيظهر، والرجوع للشاشة الأولانية', () {
    const second = ReminderAlert(name: 'ميعاد الدكتور', time: TimeOfDay(hour: 10, minute: 30));
    nav.openSee();
    nav.showReminder(alert);
    nav.showReminder(second);
    expect(nav.alert, second);
    nav.closeReminder();
    expect(nav.page, AinPage.see);
  });

  test('بيبلّغ الشاشة بس لما حاجة تتغير', () {
    var calls = 0;
    nav.addListener(() => calls++);
    nav.goHome();
    expect(calls, 0);
    nav.openSee();
    nav.openSee();
    expect(calls, 1);
  });

  test('إضافة تذكير من «للعيلة»: من غير شريط، والرجوع للإعدادات', () {
    nav.openTab(AinTab.settings);
    nav.openAddReminder();
    expect(nav.page, AinPage.addReminder);
    expect(nav.showsBottomBar, isFalse);
    expect(nav.cameraAllowed, isFalse);
    expect(nav.back(), isTrue);
    expect(nav.page, AinPage.settings);
  });
}
