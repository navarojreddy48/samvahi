import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Shows private reminders on this phone. Receives only a number, a time and fixed words: never a name or amount (FR-13).
abstract interface class ReminderScheduler {
  /// False when Android blocks notifications, or when they can't be used at all. The app works without them.
  Future<bool> requestPermission();
  Future<bool> allowed();
  Future<void> replaceAll(Map<int, DateTime> reminders, {required String title, required String body, required String channel});

  /// One notification now, with fixed words. A tap gives [screen] to [tapped]. Silent where notifications are blocked.
  Future<void> show(int id, {required String title, required String body, required String channel, required String screen});

  /// Screens asked for by tapping what [show] raised, including the tap that started the app.
  Stream<String> get tapped;
}

class AndroidReminders implements ReminderScheduler {
  AndroidReminders();
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;
  final _taps = StreamController<String>.broadcast();

  Future<void> _init() async {
    try {
      await (_ready ??= _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
        onDidReceiveNotificationResponse: (tap) {
          if (tap.payload case final screen?) _taps.add(screen);
        },
      ));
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
  Stream<String> get tapped async* {
    try {
      await _init();
      final start = await _plugin.getNotificationAppLaunchDetails();
      if (start?.didNotificationLaunchApp ?? false) {
        if (start?.notificationResponse?.payload case final screen?) yield screen;
      }
    } on PlatformException {
      return;
    }
    yield* _taps.stream;
  }

  @override
  Future<void> show(int id, {required String title, required String body, required String channel, required String screen}) async {
    await _init();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      // The channel Firebase makes for shared activity, so Android lists one.
      notificationDetails: NotificationDetails(android: AndroidNotificationDetails('fcm_fallback_notification_channel', channel)),
      payload: screen,
    );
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
