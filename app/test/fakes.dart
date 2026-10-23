import 'dart:async';

import 'package:ain/camera/camera_adapter.dart';
import 'package:ain/camera/permission_adapter.dart';
import 'package:flutter/widgets.dart';

class FakePermission implements PermissionAdapter {
  FakePermission(this.current, {CameraPermission? onRequest}) : onRequest = onRequest ?? current;

  /// اللي status() بترجعه.
  CameraPermission current;

  /// اللي request() بترجعه (وبتبقى هي الحالة بعدها).
  CameraPermission onRequest;

  /// لو مش null: request() بتستنى لحد ما الاختبار يكمّلها.
  Completer<void>? requestGate;

  int statusCalls = 0;
  int requestCalls = 0;
  int settingsCalls = 0;

  @override
  Future<CameraPermission> status() async {
    statusCalls++;
    return current;
  }

  @override
  Future<CameraPermission> request() async {
    requestCalls++;
    await requestGate?.future;
    current = onRequest;
    return current;
  }

  @override
  Future<void> openSettings() async => settingsCalls++;
}

class FakeCamera implements CameraAdapter {
  FakeCamera([this.result = CameraOpenResult.opened]);

  CameraOpenResult result;
  Completer<void>? openGate;
  int openCalls = 0;
  int closeCalls = 0;
  bool isOpen = false;

  @override
  Future<CameraOpenResult> open() async {
    openCalls++;
    await openGate?.future;
    isOpen = result == CameraOpenResult.opened;
    return result;
  }

  @override
  Widget buildPreview() => const SizedBox.expand(key: Key('fake-preview'));

  @override
  Future<void> close() async {
    closeCalls++;
    isOpen = false;
  }
}
