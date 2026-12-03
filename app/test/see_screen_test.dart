import 'dart:async';

import 'package:ain/camera/camera_adapter.dart';
import 'package:ain/camera/camera_frame.dart';
import 'package:ain/camera/permission_adapter.dart';
import 'package:ain/l10n/app_localizations.dart';
import 'package:ain/money/money_logic.dart';
import 'package:ain/screens/see_screen.dart';
import 'package:ain/vision/frame_ocr.dart';
import 'package:ain/vision/local_objects.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';
import 'fakes.dart';

class _PendingOcrReader implements OcrReader {
  final result = Completer<String>();
  int requests = 0;
  bool disposed = false;

  @override
  Future<String> read(CameraFrame frame) {
    requests++;
    return result.future;
  }

  @override
  void dispose() => disposed = true;
}

class _PendingSceneReader implements SceneReader {
  final result = Completer<List<String>>();

  @override
  Future<List<String>> identify(CameraFrame frame) => result.future;
}

void main() {
  late FakePermission permission;
  late FakeCamera camera;
  late FakeDetector detector;
  late FakeSpeaker speaker;

  /// الحكم من 3 لقطات (average_frames في money.json).
  Future<void> sendFrames(WidgetTester tester, [int n = 3]) async {
    for (var i = 0; i < n; i++) {
      camera.onFrame!(blankFrame());
      await tester.pumpAndSettle();
    }
  }

  /// التطبيق بيفتح على الرئيسية، وبعدين بيدوس «شوف».
  Future<Harness> pumpApp(
    WidgetTester tester,
    CameraPermission p, {
    CameraPermission? onRequest,
    CameraOpenResult open = CameraOpenResult.opened,
    bool modelLoads = true,
    bool voice = true,
    bool diagnostics = false,
    bool gpuWorks = true,
  }) async {
    final h = await pumpAin(
      tester,
      permission: p,
      onRequest: onRequest,
      open: open,
      modelLoads: modelLoads,
      voice: voice,
      diagnostics: diagnostics,
      gpuWorks: gpuWorks,
    );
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

  testWidgets('the accessible counting control starts, resets and reports the final total', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, CameraPermission.granted);
    expect(find.bySemanticsLabel(s.moneyCountButton), findsOneWidget);
    await tapKey(tester, 'see-count');
    detector.next = const [Detection(3, 0.95)];
    await sendFrames(tester);
    expect(speaker.said.last, contains(s.moneyCountTotal(s.num50)));
    await tapKey(tester, 'see-count-reset');
    await tapKey(tester, 'see-count');
    expect(speaker.said.last, s.moneyCountFinished(s.num0));
    handle.dispose();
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

    Future<Harness> pumpCameraScreen(
      WidgetTester tester,
      _PendingOcrReader reader, {
      required bool consent,
      SceneReader sceneReader = const LocalObjectReader(),
    }) async {
      final h = await pumpAin(tester);
      await h.settings.setConsent(consent);
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppStrings.localizationsDelegates,
        supportedLocales: AppStrings.supportedLocales,
        home: Scaffold(body: SeeScreen(
          gate: h.gate,
          money: h.money,
          settings: h.settings,
          onStop: () {},
          createOcrReader: () => reader,
          sceneReader: sceneReader,
        )),
      ));
      await tester.pumpAndSettle();
      h.camera.onFrame!(blankFrame());
      return h;
    }

  testWidgets('object discovery works without uploading a frame or enabling consent', (tester) async {
    final scene = _PendingSceneReader();
    final ocr = _PendingOcrReader();
    final h = await pumpCameraScreen(tester, ocr, consent: false, sceneReader: scene);
    await tapKey(tester, 'see-objects');
    expect(h.speaker.said.last, s.sceneWorking);
    scene.result.complete(['موبايل']);
    await tester.pumpAndSettle();
    expect(h.speaker.said.last, s.sceneObjects('موبايل'));
    expect(ocr.requests, 0);
  });

  testWidgets('backgrounding silences a late object detection result', (tester) async {
    final scene = _PendingSceneReader();
    final h = await pumpCameraScreen(tester, _PendingOcrReader(), consent: false, sceneReader: scene);
    await tapKey(tester, 'see-objects');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    scene.result.complete(['موبايل']);
    await tester.pumpAndSettle();
    expect(h.speaker.said, isNot(contains(s.sceneObjects('موبايل'))));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  });

  group('OCR', () {
    testWidgets('does not send a camera frame without sharing consent', (tester) async {
      final reader = _PendingOcrReader();
      await pumpCameraScreen(tester, reader, consent: false);
      await tapKey(tester, 'see-ocr');
      expect(reader.requests, 0);
      expect(find.text(s.ocrNeedsConsent), findsOneWidget);
    });

    testWidgets('reads a successful transcription with a safety message', (tester) async {
      final reader = _PendingOcrReader();
      final h = await pumpCameraScreen(tester, reader, consent: true);
      await tapKey(tester, 'see-ocr');
      expect(reader.requests, 1);
      reader.result.complete('AIN');
      await tester.pumpAndSettle();
      expect(h.speaker.said.last, s.ocrTranscription('AIN'));
      expect(find.text(s.ocrTranscription('AIN')), findsOneWidget);
      expect(reader.disposed, isTrue);
    });

    testWidgets('backgrounding cancels OCR and a late result stays silent', (tester) async {
      final reader = _PendingOcrReader();
      final h = await pumpCameraScreen(tester, reader, consent: true);
      await tapKey(tester, 'see-ocr');
      expect(reader.requests, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(reader.disposed, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      reader.result.complete('Late');
      await tester.pumpAndSettle();
      expect(h.speaker.said, isNot(contains(s.ocrTranscription('Late'))));
      expect(find.textContaining('Late'), findsNothing);
    });
  });

  group('الفلوس على الشاشة', () {
    testWidgets('الكاميرا بتبعت لقطاتها للموديل، والصوت شغال: مفيش كلام مكتوب', (tester) async {
      await pumpApp(tester, CameraPermission.granted);
      detector.next = const [Detection(3, 0.95)];
      await sendFrames(tester);
      expect(speaker.said, [s.money50]);
      expect(find.byKey(const Key('money-note')), findsNothing);
    });

    testWidgets('مفيش صوت عربي: رسالة واضحة مرة واحدة، وبعدين الجملة مكتوبة بـ Semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, CameraPermission.granted, voice: false);
      expect(find.text(s.arabicVoiceMissing), findsOneWidget);
      expect(
        tester.getSemantics(find.text(s.arabicVoiceMissing)).getSemanticsData().flagsCollection.isLiveRegion,
        isTrue,
      );

      detector.next = const [Detection(1, 0.95)];
      await sendFrames(tester);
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
      await sendFrames(tester);
      await tapKey(tester, 'see-stop');
      await tapKey(tester, 'home-see');
      expect(camera.isOpen, isTrue);
      await sendFrames(tester);
      expect(speaker.said, [s.money50, s.money50]);
    });
  });

  group('الضغطة على الكاميرا (لحد T23)', () {
    testWidgets('بتعيد النتيجة على طول، وليها وصف لقارئ الشاشة', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, CameraPermission.granted);
      detector.next = const [Detection(3, 0.95)];
      await sendFrames(tester);
      await tapKey(tester, 'see-repeat');
      expect(speaker.said, [s.money50, s.money50]);
      final data = tester.getSemantics(find.byKey(const Key('camera-preview'))).getSemanticsData();
      expect(data.label, s.cameraOn);
      expect(data.hint, s.seeRepeatHint);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expectAllLabelled(tester);
      handle.dispose();
    });

    testWidgets('مفيش ورق: «مش شايف فلوس قدامي»', (tester) async {
      await pumpApp(tester, CameraPermission.granted);
      await tapKey(tester, 'see-repeat');
      expect(speaker.said, [s.moneyNothing]);
    });

    testWidgets('«وقّف» مابيعيدش النتيجة', (tester) async {
      await pumpApp(tester, CameraPermission.granted);
      await tapKey(tester, 'see-stop');
      expect(speaker.said, isEmpty);
    });
  });

  group('شاشة التشخيص (debug بس)', () {
    testWidgets('مقفولة: مفيش تشخيص على الكاميرا', (tester) async {
      await pumpApp(tester, CameraPermission.granted);
      expect(find.byKey(const Key('debug-panel')), findsNothing);
    });

    testWidgets('مفتوحة: الأوقات والسبب وكل ورقة، والضغطة لسه بتعيد، وكل حاجة ليها وصف', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, CameraPermission.granted, diagnostics: true);
      expect(find.byKey(const Key('debug-panel')), findsOneWidget);
      expect(find.text(s.diagQuiet(s.diagQuietNoBills)), findsOneWidget);

      detector.next = const [Detection(3, 0.95, Box(0.1, 0.3, 0.4, 0.7))];
      await sendFrames(tester, 2);
      expect(find.text(s.diagQuiet(s.diagQuietCollecting)), findsOneWidget);
      // وقت التجهيز والموديل من الموديل الوهمي (40 و120 مللي)؛ المنطق بيتقاس بجد.
      final timesPrefix = s.diagTimes('40', '120', '|', '', '').split('|').first;
      expect(find.textContaining(timesPrefix), findsOneWidget);
      expect(find.textContaining('egp50_paper 0.95'), findsOneWidget);
      expect(find.textContaining('(2/3)'), findsOneWidget);
      expect(find.textContaining(s.diagBackend('CPU', '4')), findsOneWidget);

      await sendFrames(tester, 1);
      expect(find.text(s.diagQuiet(s.diagQuietSpoke)), findsOneWidget);

      await tapKey(tester, 'see-repeat');
      expect(speaker.said, [s.money50, s.money50]);
      expectAllLabelled(tester);
      handle.dispose();
    });

    testWidgets('زرار GPU بيجرّبه، ولو فشل بيقول ورجع CPU', (tester) async {
      await pumpApp(tester, CameraPermission.granted, diagnostics: true, gpuWorks: false);
      expect(find.text(s.diagTryGpu), findsOneWidget);
      await tapKey(tester, 'debug-gpu');
      expect(detector.loadRequests.contains(true), isTrue);
      expect(find.text(s.diagGpuFailed), findsOneWidget);
      expect(find.textContaining(s.diagBackend('CPU', '4')), findsOneWidget);
    });

    testWidgets('الـ GPU اشتغل: الزرار بيبقى «ارجع CPU»', (tester) async {
      await pumpApp(tester, CameraPermission.granted, diagnostics: true);
      await tapKey(tester, 'debug-gpu');
      expect(find.textContaining(s.diagBackend('GPU', '4')), findsOneWidget);
      expect(find.text(s.diagUseCpu), findsOneWidget);
    });
  });
}
