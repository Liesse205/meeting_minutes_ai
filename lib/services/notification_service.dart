import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/utils/app_log.dart';
import '../models/action_item.dart';
import 'user_service.dart';

/// Local deadline reminders plus FCM token registration.
///
/// Reminders are scheduled on the device (one per unfinished task, at 09:00 on
/// its deadline) so they work without a server. The weekly digest in
/// `functions/index.js` can additionally push reminders for stale tasks.
class NotificationService {
  static const String _channelId = 'mmai_reminders';
  static const String _channelName = 'Task reminders';
  static const int _baseId = 4200;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      tzdata.initializeTimeZones();
      String timeZone = 'UTC';
      try {
        timeZone = (await FlutterTimezone.getLocalTimezone()).identifier;
      } catch (_) {
        // Falls back to UTC when the platform channel is unavailable.
      }
      tz.setLocalLocation(tz.getLocation(timeZone));

      const AndroidInitializationSettings android =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const DarwinInitializationSettings apple = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: android,
          iOS: apple,
          macOS: apple,
        ),
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          AppLog.d('Reminder tapped: ${response.payload}');
        },
      );
      _initialized = true;
    } catch (error) {
      AppLog.e('Notifications could not be initialised', error);
    }
  }

  Future<bool> requestPermission() async {
    await initialize();
    if (!_initialized) return false;
    if (Platform.isAndroid) {
      final AndroidFlutterLocalNotificationsPlugin? android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ?? false;
    }
    return true;
  }

  /// Replaces all scheduled reminders with one per unfinished task that has a
  /// deadline in the future. Completed tasks are never scheduled.
  Future<void> syncTaskReminders(
    List<ActionItem> items, {
    bool enabled = true,
  }) async {
    if (!_initialized) {
      await initialize();
      if (!_initialized) return;
    }
    if (!enabled) {
      await _plugin.cancelAll();
      return;
    }

    await _plugin.cancelAll();
    final DateTime now = DateTime.now();
    int scheduled = 0;
    for (final ActionItem item in items) {
      if (item.isDone || item.dueDate == null) continue;
      final DateTime due = DateTime(
        item.dueDate!.year,
        item.dueDate!.month,
        item.dueDate!.day,
        9,
      );
      if (due.isBefore(now)) continue;
      if (scheduled >= 25) break;
      final String when = item.isDueToday ? 'today' : 'soon';
      try {
        await _plugin.zonedSchedule(
          id: _baseId + scheduled,
          title: 'Task due $when',
          body: item.description,
          scheduledDate: tz.TZDateTime.from(due, tz.local),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: 'Reminders for action items assigned to you',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: item.id,
        );
        scheduled++;
      } catch (error) {
        AppLog.e('Could not schedule reminder for ${item.id}', error);
      }
    }
  }

  /// Stores the FCM token on the user profile so Cloud Functions can target
  /// weekly reminders. Silently does nothing without Firebase.
  Future<void> registerPushToken({
    required String uid,
    required UserService users,
  }) async {
    if (kIsWeb) return;
    try {
      final FirebaseMessaging messaging = FirebaseMessaging.instance;
      final NotificationSettings settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      // The replacement API (register/onRegistered) returns an installation ID,
      // not the FCM registration token the reminder function sends to.
      // ignore: deprecated_member_use
      final String? token = await messaging.getToken();
      if (token == null || token.isEmpty) return;
      await users.savePushToken(uid, token);
    } catch (error) {
      AppLog.e('Push token registration skipped', error);
    }
  }
}
