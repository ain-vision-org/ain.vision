// T07b: كل شاشة، والتنقّل، وSemantics لكل زرار، والكاميرا في «شوف» بس (قرار 25).
import 'package:ain/navigation/app_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  const alert = ReminderAlert(name: 'دوا الضغط', time: TimeOfDay(hour: 21, minute: 0));

  group('الرئيسية', () {
    testWidgets('زرارين «شوف» و«اتكلم» كل واحد نص الشاشة، والشريط اللي تحت', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAin(tester);
      expect(semanticsLabelOf(tester, 'home-see'), s.seeButton);
      expect(semanticsLabelOf(tester, 'home-talk'), s.talkButton);
      expect(semanticsLabelOf(tester, 'tab-home'), s.tabHome);
      expect(semanticsLabelOf(tester, 'tab-reminders'), s.tabReminders);
      expect(semanticsLabelOf(tester, 'tab-settings'), s.tabSettings);

      final see = tester.getSize(find.byKey(const Key('home-see')));
      final talk = tester.getSize(find.byKey(const Key('home-talk')));
      expect(see.height, talk.height);
      final screen = tester.getSize(find.byType(Scaffold));
      expect(see.height, greaterThan(screen.height / 3));
      expectAllLabelled(tester);
      handle.dispose();
    });

    testWidgets('الحاجة المختارة في الشريط ليها selected لقارئ الشاشة', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAin(tester);
      SemanticsNode node(String key) => tester.getSemantics(find.byKey(Key(key)));
      expect(node('tab-home'), isSemantics(isButton: true, isSelected: true));
      expect(node('tab-settings'), isSemantics(isButton: true, isSelected: false));
      await tapKey(tester, 'tab-settings');
      expect(node('tab-settings'), isSemantics(isSelected: true));
      expect(node('tab-home'), isSemantics(isSelected: false));
      handle.dispose();
    });

    testWidgets('التطبيق عربي ومن اليمين للشمال', (tester) async {
      await pumpAin(tester);
      final context = tester.element(find.byKey(const Key('home-see')));
      expect(Directionality.of(context), TextDirection.rtl);
      expect(Localizations.localeOf(context).languageCode, 'ar');
    });
  });

  group('التنقّل', () {
    testWidgets('الشريط بيفتح تذكيراتي والإعدادات ويرجع للرئيسية', (tester) async {
      await pumpAin(tester);
      await tapKey(tester, 'tab-reminders');
      expect(find.byKey(const Key('reminders-empty')), findsOneWidget);
      await tapKey(tester, 'tab-settings');
      expect(find.byKey(const Key('settings-speed')), findsOneWidget);
      await tapKey(tester, 'tab-home');
      expect(find.byKey(const Key('home-see')), findsOneWidget);
    });

    testWidgets('«اتكلم» بيفتح من غير شريط، و«اقفل» بيرجّع للرئيسية', (tester) async {
      await pumpAin(tester);
      await tapKey(tester, 'home-talk');
      expect(find.byKey(const Key('talk-word')), findsOneWidget);
      expect(find.byKey(const Key('tab-home')), findsNothing);
      await tapKey(tester, 'talk-close');
      expect(find.byKey(const Key('home-talk')), findsOneWidget);
    });

    testWidgets('زرار الرجوع من تذكيراتي والإعدادات و«اتكلم» بيرجّع للرئيسية', (tester) async {
      await pumpAin(tester);
      for (final key in ['tab-reminders', 'tab-settings', 'home-talk']) {
        if (key == 'home-talk') await tapKey(tester, 'tab-home');
        await tapKey(tester, key);
        await pressBack(tester);
        expect(find.byKey(const Key('home-see')), findsOneWidget, reason: key);
      }
    });

    testWidgets('أول تشغيل من «للعيلة»: 3 خطوات وبعدها الرئيسية', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpAin(tester);
      await tapKey(tester, 'tab-settings');
      await tapKey(tester, 'family-onboarding');

      final titles = [s.onboardingConsentTitle, s.onboardingVoiceTitle, s.onboardingPermissionsTitle];
      final buttons = [s.agreeButton, s.nextButton, s.doneButton];
      for (var i = 0; i < 3; i++) {
        expect(find.text(titles[i]), findsOneWidget);
        await showKey(tester, 'onboarding-next');
        expect(semanticsLabelOf(tester, 'onboarding-next'), buttons[i]);
        expect(find.byKey(const Key('tab-home')), findsNothing);
        expectAllLabelled(tester);
        await tapVisible(tester, 'onboarding-next');
      }
      expect(h.nav.page, AinPage.home);
      expect(find.byKey(const Key('home-see')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('أول تشغيل: جملة الموافقة ظاهرة في أول خطوة', (tester) async {
      await pumpAin(tester, start: AinPage.settings);
      await tapKey(tester, 'family-onboarding');
      expect(find.text(s.onboardingConsentText), findsOneWidget);
    });
  });

  group('الكاميرا في «شوف» بس', () {
    testWidgets('مابتفتحش في أي شاشة تانية، ولا الإذن بيتطلب', (tester) async {
      final h = await pumpAin(tester);
      expect(h.camera.openCalls, 0);
      await tapKey(tester, 'tab-reminders');
      await tapKey(tester, 'tab-settings');
      await tapKey(tester, 'family-onboarding');
      await tapVisible(tester, 'onboarding-next');
      await tapVisible(tester, 'onboarding-next');
      await tapVisible(tester, 'onboarding-next');
      await tapKey(tester, 'home-talk');
      await tapKey(tester, 'talk-close');
      h.nav.showReminder(alert);
      await tester.pumpAndSettle();
      h.nav.closeReminder();
      await tester.pumpAndSettle();
      expect(h.camera.openCalls, 0);
      // خطوة الأذونات في أول تشغيل بتشوف حالة الإذن بس (من غير طلب ومن غير ما تفتح الكاميرا).
      expect(h.permission.requestCalls, 0);

      await tapKey(tester, 'home-see');
      expect(h.camera.isOpen, isTrue);
      expect(h.camera.openCalls, 1);
    });

    testWidgets('التطبيق راح الخلفية ورجع وهو برّه «شوف»: الكاميرا مابتفتحش', (tester) async {
      final h = await pumpAin(tester);
      await tapKey(tester, 'home-see');
      await tapKey(tester, 'see-stop');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(h.camera.isOpen, isFalse);
      expect(h.camera.openCalls, 1);
    });

    testWidgets('تذكير جه وهو في «شوف»: الكاميرا تقفل، وبعد «خدته» ترجع تفتح', (tester) async {
      final h = await pumpAin(tester);
      await tapKey(tester, 'home-see');
      h.nav.showReminder(alert);
      await tester.pumpAndSettle();
      expect(h.camera.isOpen, isFalse);
      await tapKey(tester, 'alert-taken');
      expect(h.camera.isOpen, isTrue);
    });
  });

  group('«اتكلم»', () {
    testWidgets('كلمة واحدة و«اقفل»، ومفيش كاميرا', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpAin(tester);
      await tapKey(tester, 'home-talk');
      expect(find.byKey(const Key('talk-mic')), findsOneWidget);
      expect(find.byKey(const Key('talk-input')), findsOneWidget);
      expect(semanticsLabelOf(tester, 'talk-close'), s.closeButton);
      expect(h.camera.openCalls, 0);
      expectAllLabelled(tester);
      handle.dispose();
    });
  });

  group('تذكيراتي', () {
    testWidgets('فاضية: «مفيش مواعيد النهارده»', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAin(tester, start: AinPage.reminders);
      expect(find.text(s.remindersEmpty), findsOneWidget);
      expectAllLabelled(tester);
      handle.dispose();
    });
  });

  group('الإعدادات', () {
    testWidgets('صف السرعة والصوت بالاسم والقيمة، وجزء «للعيلة»', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAin(tester, start: AinPage.settings);
      final speed = tester.getSemantics(find.byKey(const Key('settings-speed'))).getSemanticsData();
      expect(speed.label, s.settingsSpeed);
      expect(speed.value, s.speedNormal);
      final voice = tester.getSemantics(find.byKey(const Key('settings-voice'))).getSemanticsData();
      expect(voice.label, s.settingsVoice);
      expect(voice.value, s.voiceNumber('1'));

      expect(find.text(s.familySection), findsOneWidget);
      expect(semanticsLabelOf(tester, 'family-add-reminder'), s.familyAddReminder);
      expect(semanticsLabelOf(tester, 'family-privacy'), s.familyPrivacy);
      expect(semanticsLabelOf(tester, 'family-onboarding'), s.familyOnboarding);
      expectAllLabelled(tester);
      handle.dispose();
    });

    testWidgets('كل صفوف الإعدادات شغالة (T15)', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAin(tester, start: AinPage.settings);
      SemanticsNode node(String key) => tester.getSemantics(find.byKey(Key(key)));
      expect(node('settings-speed'), isSemantics(isButton: true, hasEnabledState: true, isEnabled: true));
      expect(node('settings-voice'), isSemantics(hasEnabledState: true, isEnabled: true));
      expect(node('family-privacy'), isSemantics(hasEnabledState: true, isEnabled: true));
      expect(node('family-onboarding'), isSemantics(hasEnabledState: true, isEnabled: true));
      handle.dispose();
    });
  });

  group('صفحة التذكير', () {
    testWidgets('الاسم والميعاد كبار، و«خدته» و«فكّرني بعد ربع ساعة»، ومن غير شريط', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpAin(tester, start: AinPage.reminders);
      h.nav.showReminder(alert);
      await tester.pumpAndSettle();
      expect(find.text(alert.name), findsOneWidget);
      expect(find.byKey(const Key('alert-time')), findsOneWidget);
      expect(semanticsLabelOf(tester, 'alert-taken'), s.reminderTaken);
      expect(semanticsLabelOf(tester, 'alert-snooze'), s.reminderSnooze);
      expect(find.byKey(const Key('tab-home')), findsNothing);
      expectAllLabelled(tester);

      await pressBack(tester);
      expect(find.text(alert.name), findsOneWidget, reason: 'الرجوع مابيقفلهاش');

      await tapKey(tester, 'alert-snooze');
      expect(h.nav.page, AinPage.reminders);
      handle.dispose();
    });
  });
}
