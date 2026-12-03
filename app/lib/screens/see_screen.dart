import 'package:flutter/material.dart';

import '../camera/camera_gate.dart';
import '../camera/camera_frame.dart';
import '../l10n/app_localizations.dart';
import '../money/money_watcher.dart';
import '../settings/app_settings.dart';
import '../vision/frame_ocr.dart';
import '../vision/frame_quality.dart';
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
  const SeeScreen({
    super.key,
    required this.gate,
    required this.money,
    required this.onStop,
    this.settings,
    this.createOcrReader = RenderOcrReader.new,
    this.sceneReader = const LocalObjectReader(),
  });

  final CameraGate gate;
  final MoneyWatcher money;
  final VoidCallback onStop;
  final AppSettings? settings;
  final OcrReader Function() createOcrReader;
  final SceneReader sceneReader;

  @override
  State<SeeScreen> createState() => _SeeScreenState();
}

class _SeeScreenState extends State<SeeScreen> with WidgetsBindingObserver {
  late final CameraGate gate = widget.gate;
  late final MoneyWatcher money = widget.money;
  OcrReader? _ocrReader;
  CameraFrame? _lastFrame;
  bool _foreground = true;
  bool _sceneBusy = false;
  int _sceneGeneration = 0;
  String? _ocrNote;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    gate.camera.onFrame = (frame) {
      if (_foreground) _lastFrame = frame;
      money.onFrame(frame);
    };
    money.resume();
    gate.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // ساب «شوف»: الكاميرا تقفل، والفلوس تسكت وتبدأ من الأول المرة الجاية.
    money.endCount();
    money.pause();
    _lastFrame = null;
    gate.camera.onFrame = null;
    _cancelOcr();
    gate.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _foreground = false;
        _sceneGeneration++;
        _lastFrame = null;
        _cancelOcr();
        setState(() => _ocrNote = null);
        money.pause();
        gate.pause();
      case AppLifecycleState.resumed:
        _foreground = true;
        money.resume();
        gate.resume();
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _cancelOcr() {
    final reader = _ocrReader;
    _ocrReader = null;
    reader?.dispose();
  }

  Future<void> _readOcr() async {
    if (!_foreground || _ocrReader != null || _sceneBusy || money.counting) return;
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
      await money.speaker.say(s.ocrNoFrame);
      return;
    }
    final reader = widget.createOcrReader();
    setState(() {
      _ocrReader = reader;
      _ocrNote = s.ocrWorking;
    });
    money.pause();
    bool current() => mounted && identical(_ocrReader, reader);
    try {
      await money.speaker.stop();
      if (!current()) return;
      await money.speaker.say(s.ocrWorking);
      if (!current()) return;
      final text = await reader.read(frame);
      if (!current()) return;
      final message = text.isEmpty ? s.ocrEmpty : s.ocrTranscription(text);
      setState(() => _ocrNote = message);
      await money.speaker.say(message);
    } on OcrFailure catch (error) {
      if (!current()) return;
      final message = switch ((error.frameProblem, error.message)) {
        (final FrameProblem problem, _) => qualityPhrase(s, problem),
        (_, 'invalid_frame') => s.ocrInvalid,
        (_, 'large_image') => s.ocrTooLarge,
        _ => s.ocrUnavailable,
      };
      setState(() => _ocrNote = message);
      await money.speaker.say(message);
    } catch (_) {
      if (!current()) return;
      setState(() => _ocrNote = s.ocrUnavailable);
      await money.speaker.say(s.ocrUnavailable);
    } finally {
      if (current()) {
        setState(_cancelOcr);
        money.resume();
      }
    }
  }

  Future<void> _describeScene() async {
    if (!_foreground || _ocrReader != null || _sceneBusy || money.counting) return;
    final s = AppStrings.of(context);
    final frame = _lastFrame;
    if (gate.state != CameraGateState.ready || frame == null) {
      setState(() => _ocrNote = s.ocrNoFrame);
      await money.speaker.say(s.ocrNoFrame);
      return;
    }
    final generation = ++_sceneGeneration;
    bool current() => mounted && _foreground && generation == _sceneGeneration;
    setState(() {
      _sceneBusy = true;
      _ocrNote = s.sceneWorking;
    });
    money.pause();
    try {
      await money.speaker.stop();
      if (!current()) return;
      await money.speaker.say(s.sceneWorking);
      if (!current()) return;
      final labels = await widget.sceneReader.identify(frame);
      if (!current()) return;
      final message = labels.isEmpty ? s.sceneEmpty : s.sceneObjects(labels.join(s.sceneSeparator));
      setState(() => _ocrNote = message);
      await money.speaker.say(message);
    } catch (_) {
      if (!current()) return;
      setState(() => _ocrNote = s.sceneUnavailable);
      await money.speaker.say(s.sceneUnavailable);
    } finally {
      if (current()) money.resume();
      if (mounted) setState(() => _sceneBusy = false);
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
          listenable: Listenable.merge([gate, money]),
          builder: (context, _) => gate.state == CameraGateState.ready
              ? _cameraControls(s)
              : const SizedBox.shrink(),
        ),
        Padding(
          padding: const EdgeInsets.all(AinSizes.gap),
          child: BigButton(key: const Key('see-stop'), label: s.stopButton, primary: true, onPressed: widget.onStop),
        ),
      ],
    );
  }

  Widget _cameraControls(AppStrings s) {
    final busy = _ocrReader != null || _sceneBusy;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 2),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AinSizes.gap),
        child: Column(
          children: [
            Row(children: [
              Expanded(child: BigButton(
                key: const Key('see-count'),
                label: money.counting ? s.moneyCountEndButton : s.moneyCountButton,
                onPressed: busy || !money.canCount ? null : () {
                  setState(() => _ocrNote = null);
                  money.toggleCount();
                },
              )),
              const SizedBox(width: AinSizes.gap),
              Expanded(child: money.counting
                  ? BigButton(
                      key: const Key('see-count-reset'),
                      label: s.moneyCountResetButton,
                      onPressed: money.resetCount,
                    )
                  : BigButton(
                      key: const Key('see-ocr'),
                      label: s.ocrReadButton,
                      onPressed: busy ? null : _readOcr,
                    )),
            ]),
            if (!money.counting) ...[
              const SizedBox(height: AinSizes.gap / 2),
              BigButton(
                key: const Key('see-objects'),
                label: s.sceneButton,
                onPressed: busy ? null : _describeScene,
              ),
            ],
          ],
        ),
      ),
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
              hint: money.counting ? s.moneyCountRepeatHint : s.seeRepeatHint,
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
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 3),
                    child: SingleChildScrollView(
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
    if (money.counting) return money.lastPhrase;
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
