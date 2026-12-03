import 'dart:async';

import 'package:ain/navigation/app_nav.dart';
import 'package:ain/reminders/reminder.dart';
import 'package:ain/settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const speech = MethodChannel('com.ainvision.ain/offline_speech');
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void microphone(bool granted) {
    messenger.setMockMethodCallHandler(permissions, (call) async {
      expect(call.method, 'requestPermissions');
      return {7: granted ? 1 : 0};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
    addTearDown(() => messenger.setMockMethodCallHandler(speech, null));
  }

  testWidgets('spoken Egyptian commands use the local recognizer after a tap', (tester) async {
    microphone(true);
    var listens = 0;
    messenger.setMockMethodCallHandler(speech, (call) async {
      if (call.method != 'listen') return null;
      listens++;
      return 'عندي ايه النهارده';
    });
    final h = await pumpAin(tester, start: AinPage.talk);
    expect(listens, 0);
    await tapKey(tester, 'talk-mic');
    expect(listens, 1);
    expect(h.speaker.said.last, s.remindersEmpty);
  });

  testWidgets('a denied microphone leaves typed commands usable', (tester) async {
    microphone(false);
    messenger.setMockMethodCallHandler(speech, (call) async {
      expect(call.method, isNot('listen'));
      return null;
    });
    final h = await pumpAin(tester, start: AinPage.talk);
    await tapKey(tester, 'talk-mic');
    expect(find.text(s.voiceMicrophoneDenied), findsOneWidget);
    await tester.enterText(find.byKey(const Key('talk-input')), 'عندي ايه النهارده');
    await tapKey(tester, 'talk-parse');
    expect(h.speaker.said.last, s.remindersEmpty);
  });

  testWidgets('backgrounding cancels the microphone and discards a late transcript', (tester) async {
    microphone(true);
    final transcript = Completer<String>();
    var canceled = false;
    messenger.setMockMethodCallHandler(speech, (call) async {
      if (call.method == 'listen') return transcript.future;
      canceled = true;
      return null;
    });
    final h = await pumpAin(tester, start: AinPage.talk);
    await tapKey(tester, 'talk-mic');
    expect(find.text(s.voiceListening), findsWidgets);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(canceled, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    transcript.complete('عندي ايه النهارده');
    await tester.pumpAndSettle();
    expect(h.speaker.said, isEmpty);
  });

  testWidgets('voice commands read today reminders without cloud', (tester) async {
    final h = await pumpAin(tester, start: AinPage.talk);
    await h.reminders.add(name: 'دوا الضغط', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
    await tester.enterText(find.byKey(const Key('talk-input')), 'عندي ايه النهارده');
    await tapKey(tester, 'talk-parse');
    expect(h.speaker.said.last, contains('دوا الضغط'));
    expect(h.reminders.reminders.length, 1);
  });

  testWidgets('voice deletion needs confirmation, cancel does not delete', (tester) async {
    final h = await pumpAin(tester, start: AinPage.talk);
    await h.reminders.add(name: 'دوا الضغط', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
    await tester.enterText(find.byKey(const Key('talk-input')), 'امسح تذكير الضغط');
    await tapKey(tester, 'talk-parse');
    expect(find.byKey(const Key('talk-confirm')), findsOneWidget);
    expect(h.reminders.reminders.length, 1);
    await tapKey(tester, 'talk-cancel');
    expect(h.reminders.reminders.length, 1);
    await tester.enterText(find.byKey(const Key('talk-input')), 'امسح تذكير الضغط');
    await tapKey(tester, 'talk-parse');
    await tapKey(tester, 'talk-confirm');
    expect(h.reminders.reminders, isEmpty);
  });

  testWidgets('voice edit preserves repeat and needs confirmation', (tester) async {
    final h = await pumpAin(tester, start: AinPage.talk);
    await h.reminders.add(name: 'دوا الضغط', hour: 21, minute: 0, repeat: ReminderRepeat.daily);
    await tester.enterText(find.byKey(const Key('talk-input')),
        'غير ميعاد الضغط الساعة 8 الصبح');
    await tapKey(tester, 'talk-parse');
    expect(h.reminders.reminders.single.hour, 21);
    await tapKey(tester, 'talk-confirm');
    expect(h.reminders.reminders.single.hour, 8);
    expect(h.reminders.reminders.single.repeat, ReminderRepeat.daily);
  });

  testWidgets('voice speed selection updates local settings', (tester) async {
    final h = await pumpAin(tester, start: AinPage.talk);
    await tester.enterText(find.byKey(const Key('talk-input')), 'أبطأ');
    await tapKey(tester, 'talk-parse');
    expect(h.settings.speed, SpeechSpeed.slower);
    await tester.enterText(find.byKey(const Key('talk-input')), 'أسرع');
    await tapKey(tester, 'talk-parse');
    expect(h.settings.speed, SpeechSpeed.faster);
  });
}
