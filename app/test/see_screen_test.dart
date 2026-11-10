import 'package:ain/camera/camera_adapter.dart';
import 'package:ain/camera/permission_adapter.dart';
import 'package:ain/money/money_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';
import 'fakes.dart';

void main() {
  late FakePermission permission;
  late FakeCamera camera;
  late FakeDetector detector;
  late FakeSpeaker speaker;

  /// التطبيق بيفتح على الرئيسية، وبعدين بيدوس «شوف».
  Future<Harness> pumpApp(
    WidgetTester tester,
    CameraPermission p, {
    CameraPermission? onRequest,
    CameraOpenResult open = CameraOpenResult.opened,
    bool modelLoads = true,
    bool voice = true,
  }) async {
    final h = await pumpAin(tester, permission: p, onRequest: onRequest, open: open, modelLoads: modelLoads, voice: voice);
    permission = h.permission;
    camera = h.camera;
    detector = h.detector;
    speaker = h.speaker;
    await tapKey(tester, 'home-see');
    return h;
  }

  testWidgets('الإذن موجود: الكاميرا بتفتح لوحدها وليها وصف لقارئ الشاشة', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, CameraPermission.granted);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(find.bySemanticsLabel(s.cameraOn), findsOneWidget);
    expect(permission.requestCalls, 0);
    handle.dispose();
  });

  testWidgets('التطبيق عربي ومن اليمين للشمال', (tester) async {
    await pumpApp(tester, CameraPermission.denied);
    final context = tester.element(find.text(s.permissionExplain));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(Localizations.localeOf(context).languageCode, 'ar');
  });

  testWidgets('أول مرة: شرح وزرار، والإذن مابيتطلبش غير بالزرار', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, CameraPermission.denied, onRequest: CameraPermission.granted);
    expect(find.text(s.permissionExplain), findsOneWidget);
    expect(permission.requestCalls, 0);
    expect(find.bySemanticsLabel(s.permissionAllowButton), findsOneWidget);
    expectAllLabelled(tester);

    await tester.tap(find.text(s.permissionAllowButton));
    await tester.pumpAndSettle();
    expect(permission.requestCalls, 1);
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('رفض مرة: بيشرح ليه، ومابيطلبش تاني لوحده', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, CameraPermission.denied);
    await tester.tap(find.text(s.permissionAllowButton));
    await tester.pumpAndSettle();
    expect(find.text(s.permissionDeniedExplain), findsOneWidget);
    expect(find.bySemanticsLabel(s.permissionTryAgainButton), findsOneWidget);
    expectAllLabelled(tester);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(permission.requestCalls, 1);
    expect(find.text(s.permissionDeniedExplain), findsOneWidget);
    handle.dispose();
  });

  testWidgets('رفض نهائي: خطوات الإعدادات وزرار بيفتحها، ولما يرجع بالإذن الكاميرا تفتح', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, CameraPermission.permanentlyDenied);
    expect(find.text(s.permissionSettingsExplain), findsOneWidget);
    expectAllLabelled(tester);

    await tester.tap(find.text(s.openSettingsButton));
    await tester.pumpAndSettle();
    expect(permission.settingsCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    permission.current = CameraPermission.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    expect(permission.requestCalls, 0);
    handle.dispose();
  });

  testWidgets('الموبايل مانع الكاميرا', (tester) async {
    await pumpApp(tester, CameraPermission.restricted);
    expect(find.text(s.permissionRestrictedExplain), findsOneWidget);
  });

  testWidgets('مفيش كاميرا', (tester) async {
    await pumpApp(tester, CameraPermission.granted, open: CameraOpenResult.noCamera);
    expect(find.text(s.noCamera), findsOneWidget);
  });

  testWidgets('الكاميرا فشلت: رسالة وزرار «جرّب تاني»', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, CameraPermission.granted, open: CameraOpenResult.failed);
    expect(find.text(s.cameraFailed), findsOneWidget);
    expectAllLabelled(tester);
    camera.result = CameraOpenResult.opened;
    await tester.tap(find.text(s.tryAgainButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fake-preview')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('التطبيق راح الخلفية: الكاميرا بتتقفل', (tester) async {
    await pumpApp(tester, CameraPermission.granted);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(camera.isOpen, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.isOpen, isTrue);
  });

  group('الفلوس على الشاشة', () {
    testWidgets('الكاميرا بتبعت لقطاتها للموديل، والصوت شغال: مفيش كلام مكتوب', (tester) async {
      await pumpApp(tester, CameraPermission.granted);
      detector.next = const [Detection(3, 0.95)];
      camera.onFrame!(blankFrame());
      await tester.pumpAndSettle();
      expect(speaker.said, [s.money50]);
      expect(find.byKey(const Key('money-note')), findsNothing);
    });

    testWidgets('مفيش صوت عربي: رسالة واضحة مرة واحدة، وبعدين الجملة مكتوبة بـ Semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, CameraPermission.granted, voice: false);
      expect(find.text(s.arabicVoiceMissing), findsOneWidget);
      expect(tester.getSemantics(find.text(s.arabicVoiceMissing)).getSemanticsData().flagsCollection.isLiveRegion, isTrue);

      detector.next = const [Detection(1, 0.95)];
      camera.onFrame!(blankFrame());
      await tester.pumpAndSettle();
      expect(find.text(s.arabicVoiceMissing), findsNothing);
      expect(find.bySemanticsLabel(s.money10), findsOneWidget);
      expectAllLabelled(tester);
      handle.dispose();
    });

    testWidgets('الموديل مااشتغلش: رسالة على الشاشة', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, CameraPermission.granted, modelLoads: false);
      expect(find.bySemanticsLabel(s.moneyModelFailed), findsOneWidget);
      handle.dispose();
    });
  });

  group('«وقّف»', () {
    testWidgets('زرار كبير بكلمة «وقّف»، وبيقفل الكاميرا ويرجع للرئيسية', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, CameraPermission.granted);
      expect(camera.isOpen, isTrue);
      expect(semanticsLabelOf(tester, 'see-stop'), s.stopButton);
      expectAllLabelled(tester);

      await tapKey(tester, 'see-stop');
      expect(camera.isOpen, isFalse);
      expect(find.byKey(const Key('home-see')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('«وقّف» ظاهر حتى وهو بيشرح إذن الكاميرا', (tester) async {
      await pumpApp(tester, CameraPermission.denied);
      expect(find.text(s.permissionExplain), findsOneWidget);
      await tapKey(tester, 'see-stop');
      expect(find.byKey(const Key('home-see')), findsOneWidget);
      expect(permission.requestCalls, 0);
    });

    testWidgets('زرار الرجوع في الموبايل زي «وقّف»', (tester) async {
      await pumpApp(tester, CameraPermission.granted);
      await pressBack(tester);
      expect(camera.isOpen, isFalse);
      expect(find.byKey(const Key('home-talk')), findsOneWidget);
    });

    testWidgets('رجع لـ«شوف» تاني: الكاميرا بتفتح، ونفس الورقة بتتقال تاني', (tester) async {
      await pumpApp(tester, CameraPermission.granted);
      detector.next = const [Detection(3, 0.95)];
      camera.onFrame!(blankFrame());
      await tester.pumpAndSettle();
      await tapKey(tester, 'see-stop');
      await tapKey(tester, 'home-see');
      expect(camera.isOpen, isTrue);
      camera.onFrame!(blankFrame());
      await tester.pumpAndSettle();
      expect(speaker.said, [s.money50, s.money50]);
    });
  });
}
