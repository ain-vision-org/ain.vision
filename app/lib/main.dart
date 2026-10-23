import 'package:flutter/material.dart';

import 'app.dart';
import 'camera/camera_adapter.dart';
import 'camera/camera_gate.dart';
import 'camera/permission_adapter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final gate = CameraGate(
    permission: const PermissionHandlerAdapter(),
    camera: PluginCameraAdapter(),
  );
  runApp(AinApp(gate: gate));
}
