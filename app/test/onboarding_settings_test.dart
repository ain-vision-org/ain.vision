// T15: أول تشغيل (الموافقة، والصوت، والأذونات) والإعدادات (السرعة، والصوت، والخصوصية).
import 'package:ain/camera/permission_adapter.dart';
import 'package:ain/navigation/app_nav.dart';
import 'package:ain/reminders/alarm_adapter.dart';
import 'package:ain/settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';
import 'fakes.dart';

void main() {
  group('أول تشغيل', () {
    testWidgets('الخطوات التلاتة بالضغط، وفي الآخر الرئيسية وشرح صوتي، وبيتحفظ إنه خلص', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpAin(tester, start: AinPage.onboarding, onRequest: CameraPermission.granted, permission: CameraPermission.denied);
      expect(find.text(s.onboardingConsentTitle), findsOneWidget);
      expect(find.text(s.privacyText), findsOneWidget);
      await showKey(tester, 'onboarding-disagree');
      expect(semanticsLabelOf(tester, 'onboarding-disagree'), s.disagreeButton);
      expectAllLabelled(tester);
      await tapVisible(tester, 'onboarding-next');
      expect(h.settings.consent, isTrue);

      // الصوت: صوتين، والضغط بيختار ويسمّع مثال.
      expect(find.text(s.onboardingVoiceTitle), findsOneWidget);
      expect(semanticsLabelOf(tester, 'onboarding-voice-0'), s.voiceNumber('1'));
      expectAllLabelled(tester);
      await tapKey(tester, 'onboarding-voice-1');
      expect(h.speaker.voice, h.speaker.voices[1]);
      expect(h.speaker.said.last, s.voiceSample);
      expect(
        tester.getSemantics(find.byKey(const Key('onboarding-voice-1'))),
        isSemantics(isSelected: true),
      );
      await tapVisible(tester, 'onboarding-next');

      // الأذونات: كل واحد بيتطلب بضغطة بس.
      expect(find.text(s.onboardingPermissionsTitle), findsOneWidget);
      expect(h.permission.requestCalls, 0);
      expectAllLabelled(tester);
      await tapKey(tester, 'onboarding-perm-camera');
      expect(h.permission.requestCalls, 1);
      expect(tester.getSemantics(find.byKey(const Key('onboarding-perm-camera'))).getSemanticsData().value, s.permissionAllowed);
      await tapKey(tester, 'onboarding-perm-notifications');
      expect(h.alarms.requestCalls, 1);
      await tapKey(tester, 'onboarding-perm-fullscreen');
      expect(h.alarms.fullScreenCalls, 1);
      expect(h.camera.openCalls, 0);

      await tapVisible(tester, 'onboarding-next');
      expect(h.nav.page, AinPage.home);
      expect(h.settings.onboarded, isTrue);
      expect(h.speaker.said.last, s.onboardingIntro);
      handle.dispose();
    });

    testWidgets('رفض الموافقة: بيتحفظ، وبيقول إن الفلوس والتذكيرات بس اللي شغالين، ويكمّل', (tester) async {
      final h = await pumpAin(tester, start: AinPage.onboarding);
      await tapVisible(tester, 'onboarding-disagree');
      expect(h.settings.consent, isFalse);
      expect(h.speaker.said.last, s.consentRefusedNote);
      expect(h.nav.onboardingStep, OnboardingStep.voice);
    });

    testWidgets('مفيش صوت عربي: رسالة بدل الاختيار', (tester) async {
      await pumpAin(tester, start: AinPage.onboarding, voice: false);
      await tapVisible(tester, 'onboarding-next');
      expect(find.byKey(const Key('onboarding-no-voice')), findsOneWidget);
    });
  });

  group('الإعدادات', () {
    testWidgets('السرعة: عادي ← أسرع ← أبطأ ← عادي، وكل مرة بيسمع مثال، والسرعة من speech.json', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpAin(tester, start: AinPage.settings);
      String value() => tester.getSemantics(find.byKey(const Key('settings-speed'))).getSemanticsData().value;
      expect(value(), s.speedNormal);
      final rates = realSpeechConfig().rates;
      await tapKey(tester, 'settings-speed');
      expect(value(), s.speedFaster);
      expect(h.speaker.rate, rates[SpeechSpeed.faster]);
      expect(h.speaker.said.last, s.voiceSample);
      await tapKey(tester, 'settings-speed');
      expect(value(), s.speedSlower);
      expect(h.speaker.rate, rates[SpeechSpeed.slower]);
      await tapKey(tester, 'settings-speed');
      expect(value(), s.speedNormal);
      handle.dispose();
    });

    testWidgets('أوامر الصوت تغيّر سرعة الكلام مباشرة وتتحفظ من غير API', (tester) async {
      final h = await pumpAin(tester, start: AinPage.settings);
      await h.settings.setSpeed(SpeechSpeed.slower, playSample: false);
      expect(h.settings.speed, SpeechSpeed.slower);
      expect(h.speaker.rate, realSpeechConfig().rates[SpeechSpeed.slower]);
      final again = AppSettings(store: h.store, speaker: FakeSpeaker(), config: realSpeechConfig(), strings: s);
      await again.load();
      expect(again.speed, SpeechSpeed.slower);
    });

    testWidgets('الصوت: الصف بيلف على الأصوات ويسمّع مثال', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpAin(tester, start: AinPage.settings);
      String value() => tester.getSemantics(find.byKey(const Key('settings-voice'))).getSemanticsData().value;
      expect(value(), s.voiceNumber('1'));
      await tapKey(tester, 'settings-voice');
      expect(value(), s.voiceNumber('2'));
      expect(h.speaker.voice, h.speaker.voices[1]);
      await tapKey(tester, 'settings-voice');
      expect(value(), s.voiceNumber('1'));
      handle.dispose();
    });

    testWidgets('الإعدادات بتتحفظ على الموبايل وترجع لما التطبيق يفتح تاني', (tester) async {
      final h = await pumpAin(tester, start: AinPage.settings);
      await tapKey(tester, 'settings-speed');
      await h.settings.finishOnboarding();
      final again = AppSettings(store: h.store, speaker: FakeSpeaker(), config: realSpeechConfig(), strings: s);
      await again.load();
      expect(again.speed, SpeechSpeed.faster);
      expect(again.onboarded, isTrue);
      expect((again.speaker as FakeSpeaker).rate, realSpeechConfig().rates[SpeechSpeed.faster]);
    });

    testWidgets('الخصوصية: النص، والموافقة بتتغيّر لما يدوس، والرجوع للإعدادات', (tester) async {
      final handle = tester.ensureSemantics();
      final h = await pumpAin(tester, start: AinPage.settings);
      await tapVisible(tester, 'family-privacy');
      expect(h.nav.page, AinPage.privacy);
      expect(find.text(s.privacyText), findsOneWidget);
      expectAllLabelled(tester);
      String value() => tester.getSemantics(find.byKey(const Key('privacy-consent'))).getSemanticsData().value;
      await showKey(tester, 'privacy-consent');
      expect(value(), s.consentRefused);
      await tapVisible(tester, 'privacy-consent');
      expect(value(), s.consentAgreed);
      expect(h.settings.consent, isTrue);
      await pressBack(tester);
      expect(h.nav.page, AinPage.settings);
      handle.dispose();
    });
  });

  test('أول شاشة: أول تشغيل لحد ما يخلص، وبعد كده الرئيسية', () {
    expect(firstPage(onboarded: false), AinPage.onboarding);
    expect(firstPage(onboarded: true), AinPage.home);
  });

  testWidgets('أول تشغيل: رفض الكاميرا أو الإشعارات بيشرح، والرفض النهائي فيه زرار للإعدادات', (tester) async {
    final handle = tester.ensureSemantics();
    final h = await pumpAin(
      tester,
      start: AinPage.onboarding,
      permission: CameraPermission.denied,
      alarms: FakeAlarms(granted: const AlarmPermissions(notifications: false, exactAlarms: true)),
    );
    await tapVisible(tester, 'onboarding-next');
    await tapVisible(tester, 'onboarding-next');
    await tapKey(tester, 'onboarding-perm-camera');
    await tester.scrollUntilVisible(find.byKey(const Key('onboarding-perm-note')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text(s.permissionDeniedExplain), findsOneWidget);

    h.permission.onRequest = CameraPermission.permanentlyDenied;
    await tapVisible(tester, 'onboarding-perm-camera');
    await tester.scrollUntilVisible(find.byKey(const Key('onboarding-perm-note')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text(s.permissionSettingsExplain), findsOneWidget);

    await tapVisible(tester, 'onboarding-perm-notifications');
    await tester.scrollUntilVisible(find.byKey(const Key('onboarding-perm-note')), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text(s.notificationsDenied), findsOneWidget);
    await tapVisible(tester, 'onboarding-open-settings');
    expect(h.alarms.settingsCalls, 1);
    expectAllLabelled(tester);
    handle.dispose();
  });
}
