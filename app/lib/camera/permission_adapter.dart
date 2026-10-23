import 'package:permission_handler/permission_handler.dart';

/// حالة إذن الكاميرا من غير ما نعتمد على مكتبة معيّنة.
enum CameraPermission { granted, denied, permanentlyDenied, restricted }

/// محوّل إذن الكاميرا: الحقيقي بيكلّم الموبايل، والاختبارات بتستخدم نسخة وهمية.
abstract class PermissionAdapter {
  /// الحالة الحالية من غير ما يظهر أي طلب للمستخدم.
  Future<CameraPermission> status();

  /// بيظهر طلب الإذن بتاع الموبايل. بيتنادى بس لما المستخدم يدوس الزرار.
  Future<CameraPermission> request();

  /// بيفتح صفحة التطبيق في إعدادات الموبايل.
  Future<void> openSettings();
}

class PermissionHandlerAdapter implements PermissionAdapter {
  const PermissionHandlerAdapter();

  @override
  Future<CameraPermission> status() async => _map(await Permission.camera.status);

  @override
  Future<CameraPermission> request() async => _map(await Permission.camera.request());

  @override
  Future<void> openSettings() async {
    await openAppSettings();
  }

  static CameraPermission _map(PermissionStatus s) {
    if (s.isGranted || s.isLimited) return CameraPermission.granted;
    if (s.isPermanentlyDenied) return CameraPermission.permanentlyDenied;
    if (s.isRestricted) return CameraPermission.restricted;
    return CameraPermission.denied;
  }
}
