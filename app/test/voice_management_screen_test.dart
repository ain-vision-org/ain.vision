import 'package:ain/navigation/app_nav.dart';
import 'package:ain/reminders/reminder.dart';
import 'package:ain/settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  testWidgets('voice commands read today's reminders without cloud', (tester) async {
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
