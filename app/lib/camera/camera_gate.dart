import 'package:flutter/foundation.dart';

import 'camera_adapter.dart';
import 'permission_adapter.dart';

enum CameraGateState {
  /// بنتأكد من الإذن أو بنفتح الكاميرا.
  checking,

  /// أول مرة: شرح وزرار «اسمح».
  needsPermission,

  /// رفض مرة: شرح ليه، وزرار يطلب تاني (مفيش طلب لوحده).
  denied,

  /// رفض نهائي: خطوات فتحه من الإعدادات.
  permanentlyDenied,

  /// الموبايل نفسه مانع الكاميرا.
  restricted,

  /// الكاميرا شغالة.
  ready,
  noCamera,
  failed,
}

/// منطق إذن الكاميرا وفتحها، منفصل عن الشاشة عشان يتختبر من غير موبايل.
///
/// القاعدة: طلب الإذن بيحصل **بس** من [requestPermission] (زرار المستخدم)،
/// عمره ما بيحصل لوحده لا في الأول ولا بعد الرفض ولا لما التطبيق يرجع.
class CameraGate extends ChangeNotifier {
  CameraGate({required this.permission, required this.camera});

  final PermissionAdapter permission;
  final CameraAdapter camera;

  CameraGateState _state = CameraGateState.checking;
  CameraGateState get state => _state;

  bool _paused = false;
  bool _requesting = false;
  bool _disposed = false;
  bool _wasDenied = false;

  /// بيزيد مع كل عملية جديدة، عشان نتيجة عملية قديمة ماتغيّرش الحالة.
  int _run = 0;

  /// أول ما الشاشة تفتح: لو الإذن موجود الكاميرا بتفتح لوحدها.
  Future<void> start() => _refresh();

  /// زرار «اسمح بالكاميرا».
  Future<void> requestPermission() async {
    if (_requesting || _disposed) return;
    _requesting = true;
    final CameraPermission result;
    try {
      result = await permission.request();
    } finally {
      _requesting = false;
    }
    if (_disposed) return;
    final run = ++_run;
    if (_paused && result == CameraPermission.granted) {
      // الكاميرا هتفتح لما التطبيق يرجع (resume).
      _set(CameraGateState.checking, run);
      return;
    }
    await _apply(result, run, afterRequest: true);
  }

  Future<void> openSettings() => permission.openSettings();

  /// زرار «جرّب تاني» لما الكاميرا تفشل.
  Future<void> retry() => _refresh();

  /// التطبيق راح الخلفية: نقفل الكاميرا.
  Future<void> pause() async {
    if (_paused) return;
    _paused = true;
    _run++;
    await camera.close();
  }

  /// التطبيق رجع (مثلًا من الإعدادات): نشوف الإذن تاني من غير ما نطلبه.
  Future<void> resume() async {
    if (!_paused) return;
    _paused = false;
    // طلب الإذن نفسه ممكن يخلّي التطبيق يروح ويرجع؛ نتيجة الطلب هي اللي تحدد.
    if (_requesting) return;
    await _refresh();
  }

  Future<void> _refresh() async {
    final run = ++_run;
    if (_state != CameraGateState.ready) _set(CameraGateState.checking, run);
    final result = await permission.status();
    if (!_current(run)) return;
    await _apply(result, run, afterRequest: false);
  }

  Future<void> _apply(CameraPermission result, int run, {required bool afterRequest}) async {
    switch (result) {
      case CameraPermission.granted:
        await _open(run);
      case CameraPermission.permanentlyDenied:
        _set(CameraGateState.permanentlyDenied, run);
      case CameraPermission.restricted:
        _set(CameraGateState.restricted, run);
      case CameraPermission.denied:
        _set(afterRequest || _wasDenied ? CameraGateState.denied : CameraGateState.needsPermission, run);
    }
  }

  Future<void> _open(int run) async {
    _set(CameraGateState.checking, run);
    final result = await camera.open();
    if (!_current(run)) {
      // اتقفلت أو اتلغت وإحنا بنفتح: مانسيبهاش مفتوحة.
      if (result == CameraOpenResult.opened) await camera.close();
      return;
    }
    _set(switch (result) {
      CameraOpenResult.opened => CameraGateState.ready,
      CameraOpenResult.noCamera => CameraGateState.noCamera,
      CameraOpenResult.failed => CameraGateState.failed,
    }, run);
  }

  bool _current(int run) => !_disposed && run == _run;

  void _set(CameraGateState next, int run) {
    if (!_current(run)) return;
    if (next == CameraGateState.denied || next == CameraGateState.permanentlyDenied) {
      _wasDenied = true;
    }
    if (next == _state) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _run++;
    camera.close();
    super.dispose();
  }
}
