import 'package:flutter/material.dart';

import '../camera/camera_gate.dart';
import '../l10n/app_localizations.dart';
import '../money/money_watcher.dart';
import '../navigation/app_nav.dart';
import '../reminders/reminder_service.dart';
import '../settings/app_settings.dart';
import '../widgets/bottom_bar.dart';
import 'add_reminder_screen.dart';
import 'home_screen.dart';
import 'manage_reminders_screen.dart';
import 'onboarding_screen.dart';
import 'privacy_screen.dart';
import 'reminder_alert_screen.dart';
import 'reminders_screen.dart';
import 'see_screen.dart';
import 'settings_screen.dart';
import 'talk_screen.dart';

/// بيعرض الشاشة اللي [AppNav] بيقول عليها، والشريط اللي تحت في الرئيسية وتذكيراتي والإعدادات.
/// زرار الرجوع في الموبايل بيمشي بـ [AppNav.back]، ومن الرئيسية بيقفل التطبيق.
class AinShell extends StatefulWidget {
  const AinShell({
    super.key,
    required this.nav,
    required this.gate,
    required this.money,
    required this.reminders,
    required this.settings,
  });

  final AppNav nav;
  final CameraGate gate;
  final MoneyWatcher money;
  final ReminderService reminders;
  final AppSettings settings;

  @override
  State<AinShell> createState() => _AinShellState();
}

class _AinShellState extends State<AinShell> {
  AppNav get nav => widget.nav;

  @override
  void initState() {
    super.initState();
    // الموديل والصوت بيتحمّلوا مرة واحدة أول ما التطبيق يفتح (من غير نت).
    widget.money.start();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([nav, widget.reminders, widget.settings]),
      builder: (context, _) {
        final tab = nav.tab;
        return PopScope(
          canPop: nav.page == AinPage.home,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) nav.back();
          },
          child: Scaffold(
            body: SafeArea(
              // KeyedSubtree: كل شاشة ليها حالتها، و«شوف» بتتقفل (والكاميرا معاها) لما تسيبها.
              child: KeyedSubtree(key: ValueKey(nav.page), child: _page()),
            ),
            bottomNavigationBar: tab == null
                ? null
                : SafeArea(child: AinBottomBar(current: tab, onSelect: nav.openTab)),
          ),
        );
      },
    );
  }

  Widget _page() {
    switch (nav.page) {
      case AinPage.home:
        return HomeScreen(onSee: nav.openSee, onTalk: nav.openTalk);
      case AinPage.see:
        return SeeScreen(gate: widget.gate, money: widget.money, onStop: nav.goHome, settings: widget.settings);
      case AinPage.talk:
        return TalkScreen(onClose: nav.goHome, reminders: widget.reminders, settings: widget.settings);
      case AinPage.reminders:
        return RemindersScreen(items: widget.reminders.today(), onRead: widget.reminders.readAloud);
      case AinPage.settings:
        return SettingsScreen(
          settings: widget.settings,
          onPrivacy: nav.openPrivacy,
          onOnboarding: nav.startOnboarding,
          onAddReminder: nav.openAddReminder,
          onManageReminders: nav.openManageReminders,
          reminderWarning: widget.reminders.permissionWarning,
          onOpenAppSettings: widget.reminders.alarms.openSettings,
        );
      case AinPage.addReminder:
        return AddReminderScreen(service: widget.reminders);
      case AinPage.manageReminders:
        return ManageRemindersScreen(reminders: widget.reminders.reminders, onEdit: nav.openEditReminder);
      case AinPage.editReminder:
        final editing = widget.reminders.repository.byId(nav.editingId ?? -1);
        if (editing == null) return ManageRemindersScreen(reminders: widget.reminders.reminders, onEdit: nav.openEditReminder);
        return AddReminderScreen(
          key: ValueKey('edit-${editing.id}'),
          service: widget.reminders,
          editing: editing,
          onDeleted: nav.openManageReminders,
        );
      case AinPage.onboarding:
        return OnboardingScreen(
          key: ValueKey(nav.onboardingStep),
          step: nav.onboardingStep,
          settings: widget.settings,
          permission: widget.gate.permission,
          alarms: widget.reminders.alarms,
          onNext: _onboardingNext,
        );
      case AinPage.privacy:
        return PrivacyScreen(settings: widget.settings);
      case AinPage.reminderAlert:
        final alert = nav.alert!;
        return ReminderAlertScreen(
          alert: alert,
          onTaken: () => _closeAlert(alert, widget.reminders.taken),
          onSnooze: () => _closeAlert(alert, widget.reminders.snooze),
        );
    }
  }

  /// «خدته» أو «فكّرني بعد ربع ساعة»: الصفحة تتقفل على طول، والحفظ أو الجدولة في الخلفية.
  void _closeAlert(ReminderAlert alert, Future<void> Function(int id) action) {
    final id = alert.id;
    nav.closeReminder();
    widget.reminders.alertClosed();
    if (id != null) action(id);
  }

  /// الخطوة اللي بعدها. بعد آخر خطوة: أول تشغيل بيتحفظ إنه خلص، والرئيسية، وشرح صوتي قصير (UC-01).
  Future<void> _onboardingNext() async {
    final last = nav.onboardingStep == OnboardingStep.permissions;
    final intro = last ? AppStrings.of(context).onboardingIntro : null;
    nav.nextOnboardingStep();
    if (intro == null) return;
    await widget.settings.finishOnboarding();
    await widget.settings.speaker.stop();
    await widget.settings.speaker.say(intro);
  }
}
