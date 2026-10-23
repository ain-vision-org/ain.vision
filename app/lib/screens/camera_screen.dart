import 'package:flutter/material.dart';

import '../camera/camera_gate.dart';
import '../l10n/app_localizations.dart';

/// الشاشة الوحيدة: الكاميرا مفتوحة، أو شرح إذن الكاميرا.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, required this.gate});

  final CameraGate gate;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  CameraGate get gate => widget.gate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    gate.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        gate.pause();
      case AppLifecycleState.resumed:
        gate.resume();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: gate,
          builder: (context, _) => _body(AppStrings.of(context)),
        ),
      ),
    );
  }

  Widget _body(AppStrings s) {
    switch (gate.state) {
      case CameraGateState.ready:
        return Semantics(
          key: const Key('camera-preview'),
          label: s.cameraOn,
          image: true,
          excludeSemantics: true,
          child: SizedBox.expand(child: gate.camera.buildPreview()),
        );
      case CameraGateState.checking:
        return _Message(text: s.cameraStarting, busy: true);
      case CameraGateState.needsPermission:
        return _Message(
          text: s.permissionExplain,
          button: s.permissionAllowButton,
          onPressed: gate.requestPermission,
        );
      case CameraGateState.denied:
        return _Message(
          text: s.permissionDeniedExplain,
          button: s.permissionTryAgainButton,
          onPressed: gate.requestPermission,
        );
      case CameraGateState.permanentlyDenied:
        return _Message(
          text: s.permissionSettingsExplain,
          button: s.openSettingsButton,
          onPressed: gate.openSettings,
        );
      case CameraGateState.restricted:
        return _Message(text: s.permissionRestrictedExplain);
      case CameraGateState.noCamera:
        return _Message(text: s.noCamera);
      case CameraGateState.failed:
        return _Message(text: s.cameraFailed, button: s.tryAgainButton, onPressed: gate.retry);
    }
  }
}

/// رسالة كبيرة في نص الشاشة، وزرار كبير تحتها لو فيه.
class _Message extends StatelessWidget {
  const _Message({required this.text, this.button, this.onPressed, this.busy = false});

  final String text;
  final String? button;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final button = this.button;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (busy)
            const Padding(
              padding: EdgeInsets.only(bottom: 24),
              child: Center(child: ExcludeSemantics(child: CircularProgressIndicator())),
            ),
          // liveRegion: قارئ الشاشة بيقرا الرسالة لوحده لما تتغير.
          Semantics(
            liveRegion: true,
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 26, height: 1.5),
            ),
          ),
          if (button != null) ...[
            const SizedBox(height: 32),
            Semantics(
              button: true,
              label: button,
              excludeSemantics: true,
              child: FilledButton(
                onPressed: onPressed,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(80),
                  backgroundColor: Colors.yellow,
                  foregroundColor: Colors.black,
                  textStyle: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
                child: Text(button),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
