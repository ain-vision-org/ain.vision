import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../l10n/app_localizations.dart';

/// ضغطة على تذكير: على الإشعار نفسه أو صفحته الكاملة ([action] = null)، أو على زرار فيه.
@immutable
class AlarmTap {
  const AlarmTap({required this.payload, this.action});

  final String? payload;

  /// [AlarmActions.taken] أو [AlarmActions.snooze]، أو null لو داس على التذكير نفسه.
  final String? action;
}

abstract final class AlarmActions {
  static const taken = 'taken';
  static const snooze = 'snooze';
}

/// الأذونات اللي التذكير محتاجها عشان يرن (11-edge-cases).
@immutable
class AlarmPermissions {
  const AlarmPermissions({required this.notifications, required this.exactAlarms});

  static const granted = AlarmPermissions(notifications: true, exactAlarms: true);

  final bool notifications;

  /// المنبّه في وقته بالظبط. من غيره التذكير بيرن بس ممكن يتأخر شوية.
  final bool exactAlarms;
}

/// محوّل الرنّة (كل خدمة ورا محوّل)، عشان المنطق يتختبر من غير موبايل.
abstract class AlarmScheduler {
  /// [onTap] بيتنادى لما المستخدم يدوس على تذكير والتطبيق شغال.
  Future<void> init(void Function(AlarmTap tap) onTap);

  /// لو التطبيق اتفتح من تذكير (صفحة كاملة، أو ضغطة على الإشعار أو زراره): الضغطة دي.
  Future<AlarmTap?> launchTap();

  /// [daily]: بيرن كل يوم في نفس الساعة بعد [at]. غير كده مرة واحدة.
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required bool daily,
    required String payload,
  });

  Future<void> cancel(int id);

  Future<void> cancelAll();

  /// حالة الأذونات من غير ما نطلب حاجة.
  Future<AlarmPermissions> permissions();

  /// بيطلب إذن الإشعارات (بعد ضغطة من المستخدم بس)، ويرجّع الحالة.
  Future<AlarmPermissions> requestPermissions();

  /// بيفتح إعدادات التطبيق في الموبايل.
  Future<void> openSettings();

  /// إذن صفحة التذكير الكاملة (أندرويد 14 وأحدث ممكن يكون مقفول): بيفتح صفحته في الإعدادات (T15).
  Future<void> requestFullScreen();

  /// صفحة التذكير اتقفلت: التطبيق مايفضلش يظهر فوق قفل الشاشة (MainActivity.kt).
  Future<void> releaseLockScreen();
}

/// الرنّة الحقيقية: flutter_local_notifications. صفحة كاملة زي المنبّه (full-screen intent)، ولو إذنها
/// مقفول أندرويد بيعرضها إشعار عادي بيرن فيه نفس الزرارين (قرار 25). بتتظبط تاني لوحدها بعد إعادة
/// تشغيل الموبايل (ScheduledNotificationBootReceiver في AndroidManifest.xml، FR-29).
class LocalNotificationsAlarms implements AlarmScheduler {
  LocalNotificationsAlarms(this.strings);

  final AppStrings strings;
  final _plugin = FlutterLocalNotificationsPlugin();

  static const channelId = 'ain_reminders';

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> init(void Function(AlarmTap tap) onTap) async {
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(await FlutterTimezone.getLocalTimezone()));
    } on Object {
      // التوقيت المحلي ماتعرفش: مصر (التسليم مصري بس، قرار 25).
      tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
    }
    await _plugin.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: (r) => onTap(AlarmTap(payload: r.payload, action: r.actionId)),
    );
  }

  @override
  Future<AlarmTap?> launchTap() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    final response = details?.notificationResponse;
    if (details == null || !details.didNotificationLaunchApp || response == null) return null;
    return AlarmTap(payload: response.payload, action: response.actionId);
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required bool daily,
    required String payload,
  }) async {
    final exact = (await _android?.canScheduleExactNotifications()) ?? true;
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(at, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          strings.reminderChannelName,
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          visibility: NotificationVisibility.public,
          actions: [
            AndroidNotificationAction(AlarmActions.taken, strings.reminderTaken, showsUserInterface: true),
            AndroidNotificationAction(AlarmActions.snooze, strings.reminderSnooze, showsUserInterface: true),
          ],
        ),
      ),
      androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: daily ? DateTimeComponents.time : null,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<AlarmPermissions> permissions() async {
    final android = _android;
    if (android == null) return AlarmPermissions.granted;
    return AlarmPermissions(
      notifications: (await android.areNotificationsEnabled()) ?? true,
      exactAlarms: (await android.canScheduleExactNotifications()) ?? true,
    );
  }

  @override
  Future<AlarmPermissions> requestPermissions() async {
    await _android?.requestNotificationsPermission();
    return permissions();
  }

  @override
  Future<void> openSettings() async {
    await ph.openAppSettings();
  }

  @override
  Future<void> requestFullScreen() async {
    await _android?.requestFullScreenIntentPermission();
  }

  static const _lockScreen = MethodChannel('com.ainvision.ain/lock_screen');

  @override
  Future<void> releaseLockScreen() async {
    try {
      await _lockScreen.invokeMethod<void>('release');
    } on Object {
      // مش أندرويد أو القناة مش موجودة: مفيش حاجة تتعمل.
    }
  }
}
