import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvahi/core/security/reminder_scheduler.dart';

/// The fault found in the release build: Android can't find the icon, so nothing can be set up.
void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  test('when notifications cannot start, permission reads as refused, scheduling fails openly and is tried again later', () async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    var broken = true;
    final asked = <String>[];
    messenger.setMockMethodCallHandler(const MethodChannel('dexterous.com/flutter/local_notifications'), (c) async {
      asked.add(c.method);
      if (broken && c.method == 'initialize') throw PlatformException(code: 'invalid_icon');
      return c.method == 'cancelAllPendingNotifications' ? null : true;
    });
    final r = AndroidReminders();
    expect(await r.requestPermission(), isFalse);
    expect(await r.allowed(), isFalse);
    await expectLater(r.replaceAll({}, title: 't', body: 'b', channel: 'c'), throwsA(isA<PlatformException>()));
    broken = false;
    await r.replaceAll({}, title: 't', body: 'b', channel: 'c');
    expect(asked.where((m) => m == 'initialize'), hasLength(4), reason: 'a failure is not remembered');
    expect(asked.last, 'cancelAllPendingNotifications');
  }, testOn: 'vm');
}
