import 'package:flutter/material.dart';

import '../camera/camera_gate.dart';
import '../camera/camera_frame.dart';
import '../l10n/app_localizations.dart';
import '../money/money_watcher.dart';
import '../settings/app_settings.dart';
import '../vision/frame_ocr.dart';
import '../vision/local_objects.dart';
import '../theme/ain_theme.dart';
import '../widgets/big_button.dart';
import 'money_debug_overlay.dart';

/// «شوف»: الكاميرا مالية الشاشة من غير نص، والفلوس بتتعرف لوحدها، وزرار كبير «وقّف» (قرار 25).
///
/// **الشاشة الوحيدة اللي الكاميرا بتفتح فيها**: بتفتح لما الشاشة تفتح، وبتقفل لما تتقفل
/// («وقّف»، أو رجوع، أو صفحة تذكير)، ولما التطبيق يروح الخلفية.
/// الضغطة على الكاميرا بتعيد نتيجة الفلوس دلوقتي (قرار 28، بدل «كرّر» لحد T23).
/// قرار 26 (الضغطة = «اتكلم») بيتحسم إزاي يتقسم مع ده في T18.
/// في نسخة الـ debug: شاشة التشخيص فوق الكاميرا (قرار 29).
class SeeScreen extends StatefulWidget {
  const SeeScreen({super.key, required this.gate, required this.money, required this.onStop, this.settings});

  final CameraGate gate;
  final MoneyWatcher money;
  final VoidCallback onStop;
  final AppSettings? settings;

  @override
  State<SeeScreen> createState() => _SeeScreenState();
}

class _SeeScreenState extends State<SeeScreen> with WidgetsBindingObserver {
  late final CameraGate gate = widget.gate;
  late final MoneyWatcher money = widget.money;
  final RenderOcrReader _ocrReader = RenderOcrReader();
  final LocalObjectReader _objects = LocalObjectReader();
  bool _sceneBusy = false;
  CameraFrame? _lastFrame;
  bool _ocrBusy = false;
  String? _ocrNote;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    gate.camera.onFrame = (frame) {
      _lastFrame = frame;
      money.onFrame(frame);
    };
    money.resume();
    gate.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // ساب «شوف»: الكاميرا تقفل، والفلوس تسكت وتبدأ من الأول المرة الجاية.
    money.pause();
    _lastFrame = null;
    _ocrReader.dispose();
    _objects.dispose();
    gate.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        money.pause();
        gate.pause();
      case AppLifecycleState.resumed:
        money.resume();
        gate.resume();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _readOcr() async {
    if (_ocrBusy || _sceneBusy) return;
    final s = AppStrings.of(context);
    if (widget.settings?.consent != true) {
      final message = s.ocrNeedsConsent;
      setState(() => _ocrNote = message);
      await money.speaker.say(message);
      return;
    }
    final frame = _lastFrame;
    if (gate.state != CameraGateState.ready || frame == null) {
      setState(() => _ocrNote = s.ocrNoFrame);
      return;
    }
    setState(() { _ocrBusy = true; _ocrNote = s.ocrWorking; });
    money.pause();
    await money.speaker.stop();
    await money.speaker.say(s.ocrWorking);
    try {
      final text = await _ocrReader.read(frame);
      if (!mounted) return;
      final message = text.isEmpty ? s.ocrEmpty : text;
      setState(() => _ocrNote = message);
      await money.speaker.say(message);
    } on OcrFailure catch (error) {
      if (!mounted) return;
      final message = switch (error.message) {
        'invalid_frame' => s.ocrInvalid,
        'large_image' => s.ocrTooLarge,
        _ => s.ocrUnavailable,
      };
      setState(() => _ocrNote = message);
      await money.speaker.say(message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _ocrNote = s.ocrUnavailable);
      await money.speaker.say(s.ocrUnavailable);
    } finally {
      if (mounted) {
        money.resume();
        setState(() => _ocrBusy = false);
      }
    }
  }


  /// Only runs after a deliberate button press, entirely on the phone.
  Future<void> _describeObjects() async {
    if (_sceneBusy || _ocrBusy) return;
    final frame = _lastFrame;
    final s = AppStrings.of(context);
    if (gate.state != CameraGateState.ready || frame == null) {
      setState(() => _ocrNote = s.ocrNoFrame);
      return;
    }
    setState(() { _sceneBusy = true; _ocrNote = s.sceneWorking; });
    money.pause();
    await money.speaker.stop();
    await money.speaker.say(s.sceneWorking);
    try {
      final labels = await _objects.identify(frame);
      if (!mounted) return;
      final message = labels.isEmpty ? s.sceneEmpty : s.sceneObjects(labels.join(' / '));
      setState(() => _ocrNote = message);
      await money.speaker.say(message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _ocrNote = s.sceneUnavailable);
      await money.speaker.say(s.sceneUnavailable);
    } finally {
      if (mounted) {
        money.resume();
        setState(() => _sceneBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([gate, money]),
            builder: (context, _) => _body(s),
          ),
        ),
        ListenableBuilder(
          listenable: gate,
          builder: (context, _) => gate.state == CameraGateState.ready
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AinSizes.gap),
                  child: BigButton(
                    key: const Key('see-ocr'),
                    label: s.ocrReadButton,
                    onPressed: _ocrBusy || _sceneBusy ? null : _readOcr,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        ListenableBuilder(
          listenable: gate,
          builder: (context, _) => gate.state == CameraGateState.ready
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AinSizes.gap),
                  child: BigButton(
                    key: const Key('see-objects'),
                    label: s.sceneButton,
                    onPressed: _sceneBusy || _ocrBusy ? null : _describeObjects,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Padding(
          padding: const EdgeInsets.all(AinSizes.gap),
          child: BigButton(key: const Key('see-stop'), label: s.stopButton, primary: true, onPressed: widget.onStop),
        ),
      ],
    );
  }

  Widget _body(AppStrings s) {
    switch (gate.state) {
      case CameraGateState.ready:
        final note = _ocrNote ?? _moneyNote(s);
        return Stack(
          children: [
            // الضغطة على الكاميرا بتعيد النتيجة الحالية (بدل «كرّر» لحد T23، قرار 28).
            Semantics(
              key: const Key('camera-preview'),
              label: s.cameraOn,
              hint: s.seeRepeatHint,
              button: true,
              excludeSemantics: true,
              onTap: money.repeat,
              child: GestureDetector(
                key: const Key('see-repeat'),
                behavior: HitTestBehavior.opaque,
                onTap: money.repeat,
                child: SizedBox.expand(child: gate.camera.buildPreview()),
              ),
            ),
            if (money.showDiagnostics) MoneyDebugOverlay(money: money),
            if (note != null)
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  key: const Key('money-note'),
                  width: double.infinity,
                  color: AinColors.overlay,
                  padding: const EdgeInsets.all(AinSizes.gap),
                  // liveRegion: قارئ الشاشة بيقرا الجملة لوحده لما تتغير.
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      note,
                      textAlign: TextAlign.center,
                      style: AinText.body.copyWith(color: AinColors.primary, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
          ],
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

  /// الكلام اللي بيظهر على الشاشة فوق الكاميرا: لو الموديل مااشتغلش، أو لو مفيش صوت عربي
  /// (رسالة «الصوت مش متاح» مرة واحدة، وبعدين آخر جملة اتقالت بدالها). لو الصوت شغال: ولا حاجة.
  String? _moneyNote(AppStrings s) {
    if (money.modelFailed) return s.moneyModelFailed;
    if (money.voiceAvailable == false) return money.lastPhrase ?? s.arabicVoiceMissing;
    return null;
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
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AinSizes.padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (busy)
              const Padding(
                padding: EdgeInsets.only(bottom: AinSizes.padding),
                child: Center(child: ExcludeSemantics(child: CircularProgressIndicator())),
              ),
            // liveRegion: قارئ الشاشة بيقرا الرسالة لوحده لما تتغير.
            Semantics(
              liveRegion: true,
              child: Text(text, textAlign: TextAlign.center, style: AinText.body.copyWith(color: AinColors.text)),
            ),
            if (button != null) ...[
              const SizedBox(height: AinSizes.padding),
              BigButton(label: button, onPressed: onPressed),
            ],
          ],
        ),
      ),
    );
  }
}
