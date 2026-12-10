import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/domain/domain.dart';
import '../domain/notification_planner.dart';

/// Native reminders. Web/desktop previews deliberately leave the OS untouched.
class NotificationService {
  NotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const _anchorPrefix = 'garaj.notification.km-anchor.';
  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _initialization;
  Future<void> _queue = Future.value();
  SharedPreferences? _preferences;

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> initialize() {
    if (!_supported) return Future.value();
    return _initialization ??= _initializeNative();
  }

  Future<void> _initializeNative() async {
    tzdata.initializeTimeZones();
    try {
      final timezone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezone.identifier));
    } catch (_) {
      // Turkey is the application's default locale if the device API is unavailable.
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _preferences = await SharedPreferences.getInstance();
  }

  /// Call only after the user enables reminders; initialization never prompts.
  /// Web and desktop have no permission to ask for and schedule nothing, so
  /// turning reminders on there is allowed and stays a setting.
  Future<bool> requestPermission() async {
    if (!_supported) return true;
    await initialize();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final requested = await android?.requestNotificationsPermission();
      return requested ?? await android?.areNotificationsEnabled() ?? false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: false, sound: true) ??
        false;
  }

  Future<void> scheduleForVehicles({
    required List<Vehicle> vehicles,
    required List<ServiceRecord> services,
    required List<OdometerReading> readings,
  }) => _serialize(() async {
    if (!_supported) return;
    await initialize();
    final now = tz.TZDateTime.now(tz.local);
    final preferences = _preferences!;
    final oldAnchors = <String, DateTime>{};
    for (final key in preferences.getKeys()) {
      if (!key.startsWith(_anchorPrefix)) continue;
      final value = DateTime.tryParse(preferences.getString(key) ?? '');
      if (value != null) {
        oldAnchors[key.substring(_anchorPrefix.length)] = value;
      }
    }
    final anchors = NotificationPlanner.activeKmAnchors(
      vehicles: vehicles,
      services: services,
      readings: readings,
      now: now,
      previous: oldAnchors,
    );
    for (final key in preferences.getKeys()) {
      if (key.startsWith(_anchorPrefix) &&
          !anchors.containsKey(key.substring(_anchorPrefix.length))) {
        await preferences.remove(key);
      }
    }
    for (final anchor in anchors.entries) {
      await preferences.setString(
        '$_anchorPrefix${anchor.key}',
        anchor.value.toUtc().toIso8601String(),
      );
    }
    final reminders = NotificationPlanner.build(
      vehicles: vehicles,
      services: services,
      readings: readings,
      now: now,
      kmAnchors: anchors,
    );
    final desired = reminders.map((reminder) => reminder.id).toSet();
    final pending = await _plugin.pendingNotificationRequests();
    for (final notification in pending) {
      if (!desired.contains(notification.id)) {
        await _plugin.cancel(id: notification.id);
      }
    }
    for (final reminder in reminders) {
      await _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        scheduledDate: reminder.scheduledFor,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'garaj_reminders_v1',
            'Araç hatırlatmaları',
            channelDescription: 'Bakım, muayene ve poliçe tarihleri',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            visibility: NotificationVisibility.private,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: false,
            presentSound: true,
          ),
        ),
        matchDateTimeComponents: reminder.repeatsWeekly
            ? DateTimeComponents.dayOfWeekAndTime
            : null,
        payload: jsonEncode({
          'vehicle_id': reminder.vehicleId,
          'kind': reminder.kind.name,
        }),
      );
    }
  });

  /// Clear reminders. Logout/account deletion also clears cycle anchors; an
  /// account switch keeps them so a returning account's weekly cadence holds.
  Future<void> cancelAll({bool clearCycleAnchors = true}) =>
      _serialize(() async {
        if (!_supported) return;
        await initialize();
        await _plugin.cancelAll();
        if (!clearCycleAnchors) return;
        for (final key in _preferences!.getKeys()) {
          if (key.startsWith(_anchorPrefix)) await _preferences!.remove(key);
        }
      });

  Future<void> _serialize(Future<void> Function() operation) {
    _queue = _queue.catchError((Object _) {}).then((_) => operation());
    return _queue;
  }
}
