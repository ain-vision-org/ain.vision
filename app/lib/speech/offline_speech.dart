import 'dart:async';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class OfflineSpeech {
  static const _channel = MethodChannel('com.ainvision.ain/offline_speech');
  int _session = 0;

  Future<String?> listen() async {
    final session = ++_session;
    final permission = await Permission.microphone.request();
    if (session != _session) return null;
    if (!permission.isGranted) throw PlatformException(code: 'permission_denied');
    try {
      return await _channel.invokeMethod<String>('listen').timeout(const Duration(seconds: 15));
    } on TimeoutException {
      if (session == _session) await cancel();
      rethrow;
    }
  }

  Future<void> cancel() async {
    _session++;
    try {
      await _channel.invokeMethod<void>('cancel');
    } on PlatformException {
      // Android also ends recognition when the activity stops.
    } on MissingPluginException {
      // The typed fallback is available without the Android channel.
    }
  }
}
