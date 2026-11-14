import 'package:flutter/material.dart';

import '../camera/permission_adapter.dart';
import '../l10n/app_localizations.dart';
import '../navigation/app_nav.dart';
import '../reminders/alarm_adapter.dart';
import '../settings/app_settings.dart';
import '../theme/ain_theme.dart';
import '../widgets/ain_row.dart';
import '../widgets/big_button.dart';

/// أول تشغيل: 3 خطوات، وحد من العيلة بيعمله، وكله بالضغط مع TalkBack ومن غير نت (قرار 25، UC-01، T15).
/// 1. الموافقة (موافق / مش موافق). 2. الصوت (يسمع ويختار). 3. الأذونات (اللي في scripts/apk_permissions.json بس:
/// الكاميرا وأذونات التذكيرات؛ المايك بيتزوّد هنا في T18).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.step,
    required this.settings,
    required this.permission,
    required this.alarms,
    required this.onNext,
  });

  final OnboardingStep step;
  final AppSettings settings;
  final PermissionAdapter permission;
  final AlarmScheduler alarms;

  /// الخطوة اللي بعدها (وبعد آخر خطوة: الرئيسية).
  final VoidCallback onNext;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  CameraPermission? _camera;
  AlarmPermissions? _alarms;

  /// شرح لو إذن اترفض (UC-01، 11-edge-cases)، وزرار يفتح إعدادات الموبايل لو محتاج.
  String? _note;
  bool _noteNeedsSettings = false;

  @override
  void initState() {
    super.initState();
    if (widget.step == OnboardingStep.permissions) _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    final camera = await widget.permission.status();
    final alarms = await widget.alarms.permissions();
    if (!mounted) return;
    setState(() {
      _camera = camera;
      _alarms = alarms;
    });
  }

  Future<void> _consent(bool agreed) async {
    final note = AppStrings.of(context).consentRefusedNote;
    await widget.settings.setConsent(agreed);
    if (!agreed) {
      await widget.settings.speaker.stop();
      await widget.settings.speaker.say(note);
    }
    widget.onNext();
  }

  Future<void> _requestCamera() async {
    final s = AppStrings.of(context);
    final status = await widget.permission.request();
    await _refreshPermissions();
    if (!mounted) return;
    final (String? note, bool needsSettings) = switch (status) {
      CameraPermission.granted => (null, false),
      CameraPermission.denied => (s.permissionDeniedExplain, false),
      CameraPermission.permanentlyDenied => (s.permissionSettingsExplain, true),
      CameraPermission.restricted => (s.permissionRestrictedExplain, false),
    };
    setState(() {
      _note = note;
      _noteNeedsSettings = needsSettings;
    });
  }

  Future<void> _requestNotifications() async {
    final s = AppStrings.of(context);
    final result = await widget.alarms.requestPermissions();
    await _refreshPermissions();
    if (!mounted) return;
    // لو لسه مقفول (اترفض، أو أندرويد مابقاش بيسأل): الشرح وزرار الإعدادات.
    final String? note = !result.notifications
        ? s.notificationsDenied
        : !result.exactAlarms
        ? s.exactAlarmsDenied
        : null;
    setState(() {
      _note = note;
      _noteNeedsSettings = note != null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (title, children) = switch (widget.step) {
      OnboardingStep.consent => (s.onboardingConsentTitle, _consentStep(s)),
      OnboardingStep.voice => (s.onboardingVoiceTitle, _voiceStep(s)),
      OnboardingStep.permissions => (s.onboardingPermissionsTitle, _permissionsStep(s)),
    };
    return ListView(
      padding: const EdgeInsets.all(AinSizes.gap),
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            title,
            key: const Key('onboarding-title'),
            textAlign: TextAlign.center,
            style: AinText.title.copyWith(color: AinColors.primary),
          ),
        ),
        const SizedBox(height: AinSizes.padding),
        ...children,
      ],
    );
  }

  List<Widget> _consentStep(AppStrings s) => [
    Text(s.onboardingConsentText, textAlign: TextAlign.center, style: AinText.body.copyWith(color: AinColors.text)),
    const SizedBox(height: AinSizes.gap),
    Text(s.privacyText, textAlign: TextAlign.center, style: AinText.body.copyWith(color: AinColors.textSecondary)),
    const SizedBox(height: AinSizes.padding),
    BigButton(key: const Key('onboarding-next'), label: s.agreeButton, primary: true, onPressed: () => _consent(true)),
    const SizedBox(height: AinSizes.gap),
    BigButton(key: const Key('onboarding-disagree'), label: s.disagreeButton, onPressed: () => _consent(false)),
  ];

  List<Widget> _voiceStep(AppStrings s) {
    final settings = widget.settings;
    return [
      ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          if (settings.voices.isEmpty) {
            return Text(
              s.arabicVoiceMissing,
              key: const Key('onboarding-no-voice'),
              textAlign: TextAlign.center,
              style: AinText.body.copyWith(color: AinColors.text),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < settings.voices.length; i++) ...[
                AinRow(
                  key: Key('onboarding-voice-$i'),
                  title: s.voiceNumber('${i + 1}'),
                  selected: settings.voiceNumber == i + 1,
                  onTap: () => settings.chooseVoice(settings.voices[i]),
                ),
                const SizedBox(height: AinSizes.gap),
              ],
            ],
          );
        },
      ),
      const SizedBox(height: AinSizes.padding),
      BigButton(key: const Key('onboarding-next'), label: s.nextButton, primary: true, onPressed: widget.onNext),
    ];
  }

  List<Widget> _permissionsStep(AppStrings s) {
    String value(bool? allowed) => allowed == true ? s.permissionAllowed : s.permissionNotYet;
    final alarms = _alarms;
    return [
      AinRow(
        key: const Key('onboarding-perm-camera'),
        title: s.permissionCameraRow,
        value: value(_camera == null ? null : _camera == CameraPermission.granted),
        onTap: _requestCamera,
      ),
      const SizedBox(height: AinSizes.gap),
      AinRow(
        key: const Key('onboarding-perm-notifications'),
        title: s.permissionNotificationsRow,
        value: value(alarms == null ? null : alarms.notifications && alarms.exactAlarms),
        onTap: _requestNotifications,
      ),
      const SizedBox(height: AinSizes.gap),
      AinRow(
        key: const Key('onboarding-perm-fullscreen'),
        title: s.permissionFullScreenRow,
        onTap: widget.alarms.requestFullScreen,
      ),
      if (_note != null) ...[
        const SizedBox(height: AinSizes.gap),
        Semantics(
          liveRegion: true,
          child: Text(
            _note!,
            key: const Key('onboarding-perm-note'),
            textAlign: TextAlign.center,
            style: AinText.body.copyWith(color: AinColors.primary),
          ),
        ),
        if (_noteNeedsSettings) ...[
          const SizedBox(height: AinSizes.gap),
          BigButton(
            key: const Key('onboarding-open-settings'),
            label: s.openSettingsButton,
            onPressed: widget.alarms.openSettings,
          ),
        ],
      ],
      const SizedBox(height: AinSizes.padding),
      BigButton(key: const Key('onboarding-next'), label: s.doneButton, primary: true, onPressed: widget.onNext),
    ];
  }
}
