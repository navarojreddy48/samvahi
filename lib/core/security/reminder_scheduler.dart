import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Shows private reminders on this phone. Receives only a number, a time and fixed words: never a name or amount (FR-13).
abstract interface class ReminderScheduler {
  /// False when Android blocks notifications, or when they can't be used at all. The app works without them.
  Future<bool> requestPermission();
  Future<bool> allowed();
  Future<void> replaceAll(Map<int, DateTime> reminders, {required String title, required String body, required String channel});
}

class AndroidReminders implements ReminderScheduler {
  AndroidReminders();
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() async {
    try {
      await (_ready ??= _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification'))));
    } on PlatformException {
      _ready = null; // Otherwise the first failure would be repeated until the app restarts.
      rethrow;
    }
  }

  AndroidFlutterLocalNotificationsPlugin get _android => _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()!;

  @override
  Future<bool> requestPermission() async {
    try {
      await _init();
      return await _android.requestNotificationsPermission() ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> allowed() async {
    try {
      await _init();
      return await _android.areNotificationsEnabled() ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> replaceAll(Map<int, DateTime> reminders, {required String title, required String body, required String channel}) async {
    await _init();
    await _plugin.cancelAllPendingNotifications();
    for (final MapEntry(key: number, value: at) in reminders.entries) {
      await _plugin.zonedSchedule(
        id: number,
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: NotificationDetails(android: AndroidNotificationDetails('reminders', channel)),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, // Needs no exact-alarm permission.
        title: title,
        body: body,
      );
    }
  }
}
