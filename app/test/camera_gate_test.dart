import 'dart:async';

import 'package:ain/camera/camera_adapter.dart';
import 'package:ain/camera/camera_gate.dart';
import 'package:ain/camera/permission_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakePermission permission;
  late FakeCamera camera;
  late CameraGate gate;

  CameraGate make(CameraPermission p, {CameraPermission? onRequest}) {
    permission = FakePermission(p, onRequest: onRequest);
    camera = FakeCamera();
    return gate = CameraGate(permission: permission, camera: camera);
  }

  tearDown(() => gate.dispose());

  test('الإذن موجود: الكاميرا بتفتح لوحدها من غير طلب', () async {
    make(CameraPermission.granted);
    await gate.start();
    expect(gate.state, CameraGateState.ready);
    expect(camera.isOpen, isTrue);
    expect(permission.requestCalls, 0);
  });

  test('أول مرة: شرح وماحدش بيطلب الإذن لوحده', () async {
    make(CameraPermission.denied);
    await gate.start();
    expect(gate.state, CameraGateState.needsPermission);
    expect(permission.requestCalls, 0);
    expect(camera.openCalls, 0);
  });

  test('الزرار بيطلب الإذن، ولو وافق الكاميرا تفتح', () async {
    make(CameraPermission.denied, onRequest: CameraPermission.granted);
    await gate.start();
    await gate.requestPermission();
    expect(permission.requestCalls, 1);
    expect(gate.state, CameraGateState.ready);
  });

  test('رفض مرة: حالة «رفض» ومفيش طلب تاني لوحده حتى لو التطبيق راح ورجع', () async {
    make(CameraPermission.denied);
    await gate.start();
    await gate.requestPermission();
    expect(gate.state, CameraGateState.denied);

    await gate.pause();
    await gate.resume();
    await gate.retry();
    expect(gate.state, CameraGateState.denied);
    expect(permission.requestCalls, 1);
  });

  test('بعد الرفض: الزرار بس هو اللي يطلب تاني', () async {
    make(CameraPermission.denied);
    await gate.start();
    await gate.requestPermission();
    permission.onRequest = CameraPermission.granted;
    await gate.requestPermission();
    expect(permission.requestCalls, 2);
    expect(gate.state, CameraGateState.ready);
  });

  test('رفض نهائي: خطوات الإعدادات، والزرار بيفتح الإعدادات من غير طلب', () async {
    make(CameraPermission.denied, onRequest: CameraPermission.permanentlyDenied);
    await gate.start();
    await gate.requestPermission();
    expect(gate.state, CameraGateState.permanentlyDenied);
    await gate.openSettings();
    expect(permission.settingsCalls, 1);
    expect(permission.requestCalls, 1);
  });

  test('رجع من الإعدادات بعد ما فتح الإذن: الكاميرا تفتح لوحدها', () async {
    make(CameraPermission.permanentlyDenied);
    await gate.start();
    expect(gate.state, CameraGateState.permanentlyDenied);
    await gate.pause();
    permission.current = CameraPermission.granted;
    await gate.resume();
    expect(gate.state, CameraGateState.ready);
    expect(permission.requestCalls, 0);
  });

  test('رجع من الإعدادات من غير ما يفتح الإذن: يفضل على خطوات الإعدادات', () async {
    make(CameraPermission.permanentlyDenied);
    await gate.start();
    await gate.pause();
    await gate.resume();
    expect(gate.state, CameraGateState.permanentlyDenied);
  });

  test('الموبايل مانع الكاميرا', () async {
    make(CameraPermission.restricted);
    await gate.start();
    expect(gate.state, CameraGateState.restricted);
  });

  test('مفيش كاميرا', () async {
    make(CameraPermission.granted);
    camera.result = CameraOpenResult.noCamera;
    await gate.start();
    expect(gate.state, CameraGateState.noCamera);
  });

  test('الكاميرا فشلت، و«جرّب تاني» بيفتحها', () async {
    make(CameraPermission.granted);
    camera.result = CameraOpenResult.failed;
    await gate.start();
    expect(gate.state, CameraGateState.failed);
    camera.result = CameraOpenResult.opened;
    await gate.retry();
    expect(gate.state, CameraGateState.ready);
  });

  test('التطبيق راح الخلفية: الكاميرا بتتقفل، ولما يرجع بتفتح تاني', () async {
    make(CameraPermission.granted);
    await gate.start();
    await gate.pause();
    expect(camera.isOpen, isFalse);
    await gate.resume();
    expect(camera.isOpen, isTrue);
    expect(gate.state, CameraGateState.ready);
  });

  test('التطبيق راح الخلفية والكاميرا لسه بتفتح: ماتفضلش مفتوحة', () async {
    make(CameraPermission.granted);
    camera.openGate = Completer<void>();
    final starting = gate.start();
    await pumpEventQueue();
    await gate.pause();
    camera.openGate!.complete();
    await starting;
    expect(camera.isOpen, isFalse);
  });

  test('التطبيق راح ورجع وطلب الإذن ظاهر: نتيجة الطلب هي اللي تحدد', () async {
    make(CameraPermission.denied, onRequest: CameraPermission.granted);
    await gate.start();
    permission.requestGate = Completer<void>();
    final requesting = gate.requestPermission();
    await pumpEventQueue();
    await gate.pause();
    await gate.resume();
    permission.requestGate!.complete();
    await requesting;
    expect(gate.state, CameraGateState.ready);
    expect(permission.requestCalls, 1);
  });

  test('وافق والتطبيق لسه في الخلفية: الكاميرا تفتح لما يرجع', () async {
    make(CameraPermission.denied, onRequest: CameraPermission.granted);
    await gate.start();
    permission.requestGate = Completer<void>();
    final requesting = gate.requestPermission();
    await pumpEventQueue();
    await gate.pause();
    permission.requestGate!.complete();
    await requesting;
    expect(camera.isOpen, isFalse);
    await gate.resume();
    expect(gate.state, CameraGateState.ready);
  });

  test('دوستين ورا بعض على الزرار: طلب واحد بس', () async {
    make(CameraPermission.denied, onRequest: CameraPermission.granted);
    await gate.start();
    permission.requestGate = Completer<void>();
    final first = gate.requestPermission();
    final second = gate.requestPermission();
    permission.requestGate!.complete();
    await Future.wait([first, second]);
    expect(permission.requestCalls, 1);
  });

  group('«شوف» بس (قرار 25): stop', () {
    test('قبل start الكاميرا مابتفتحش حتى لو التطبيق راح ورجع', () async {
      make(CameraPermission.granted);
      await gate.pause();
      await gate.resume();
      await gate.retry();
      expect(camera.openCalls, 0);
      expect(permission.statusCalls, 0);
    });

    test('stop بيقفل الكاميرا، وstart تاني بيفتحها', () async {
      make(CameraPermission.granted);
      await gate.start();
      await gate.stop();
      expect(camera.isOpen, isFalse);
      await gate.resume();
      expect(camera.isOpen, isFalse);
      await gate.start();
      expect(camera.isOpen, isTrue);
      expect(gate.state, CameraGateState.ready);
    });

    test('ساب «شوف» والكاميرا لسه بتفتح: ماتفضلش مفتوحة', () async {
      make(CameraPermission.granted);
      camera.openGate = Completer<void>();
      final starting = gate.start();
      await pumpEventQueue();
      await gate.stop();
      camera.openGate!.complete();
      await starting;
      expect(camera.isOpen, isFalse);
    });

    test('ساب «شوف» وطلب الإذن ظاهر: لو وافق الكاميرا مابتفتحش برّه «شوف»', () async {
      make(CameraPermission.denied, onRequest: CameraPermission.granted);
      await gate.start();
      permission.requestGate = Completer<void>();
      final requesting = gate.requestPermission();
      await pumpEventQueue();
      await gate.stop();
      permission.requestGate!.complete();
      await requesting;
      expect(camera.openCalls, 0);
      expect(camera.isOpen, isFalse);
    });

    test('ساب «شوف» وهو في الخلفية: لما التطبيق يرجع الكاميرا مابتفتحش', () async {
      make(CameraPermission.granted);
      await gate.start();
      await gate.pause();
      await gate.stop();
      await gate.resume();
      expect(camera.isOpen, isFalse);
      expect(camera.openCalls, 1);
    });
  });
}
