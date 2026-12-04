import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class PrayerNotificationService {
  static final PrayerNotificationService instance = PrayerNotificationService._();
  PrayerNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool enabled = true;
  String? pendingSlot;
  void Function(String slot)? onPrayerNotificationTap;

  static const String _channelId = 'verityra_prayer_bell_v2';
  static const String _channelName = 'Daily Prayer Bell';
  static const String _channelDesc = 'Three daily prayer reminders with Christian bell chime';

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      tz.initializeTimeZones();

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const initSettings = InitializationSettings(android: androidInit, iOS: darwinInit);

      await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse details) {
          final slot = _slotFromResponse(details);
          stopRingingAndReschedule(details.id);
          onPrayerNotificationTap?.call(slot);
        },
      );

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails != null && launchDetails.didNotificationLaunchApp && launchDetails.notificationResponse != null) {
        final resp = launchDetails.notificationResponse!;
        pendingSlot = _slotFromResponse(resp);
        await stopRingingAndReschedule(resp.id);
      }

      final prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool('prayer_notifications_enabled') ?? true;

      _initialized = true;
      await _ensureAndroidChannel();
      if (enabled) {
        await requestPermissions();
        await scheduleThreeDailyPrayers();
      }
    } catch (_) {
      // Never block app startup if notification setup fails on a device
    }
  }

  Future<void> setEnabled(bool value) async {
    enabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('prayer_notifications_enabled', value);
      if (value) {
        if (!_initialized) await init();
        await requestPermissions();
        await scheduleThreeDailyPrayers();
      } else {
        await _plugin.cancelAll();
      }
    } catch (_) {}
  }

  Future<void> _ensureAndroidChannel() async {
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return;
    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDesc,
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('christian_bell'),
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
    await androidImpl.createNotificationChannel(channel);
  }

  String _slotFromResponse(NotificationResponse details) {
    final p = details.payload;
    if (p == 'morning' || p == 'noon' || p == 'evening') return p!;
    switch (details.id) {
      case 101:
        return 'morning';
      case 102:
        return 'noon';
      case 103:
        return 'evening';
      default:
        return currentSlotForLocalTime(DateTime.now());
    }
  }

  static String currentSlotForLocalTime(DateTime localNow) {
    if (localNow.hour < 12) return 'morning';
    if (localNow.hour < 17) return 'noon';
    return 'evening';
  }

  static String nextPrayerLabel(String currentSlot) {
    switch (currentSlot) {
      case 'morning':
        return '12:00 PM (Noon)';
      case 'noon':
        return '8:00 PM (Evening)';
      default:
        return '7:00 AM (Tomorrow Morning)';
    }
  }

  Future<void> requestPermissions() async {
    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
    } catch (_) {}
  }

  NotificationDetails _bellDetails() {
    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.max,
      priority: Priority.high,
      sound: const RawResourceAndroidNotificationSound('christian_bell'),
      playSound: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: rings until tapped/stopped
      category: AndroidNotificationCategory.alarm,
    );
    const darwinDetails = DarwinNotificationDetails(presentSound: true);
    return NotificationDetails(android: androidDetails, iOS: darwinDetails);
  }

  Future<void> scheduleThreeDailyPrayers() async {
    if (kIsWeb || !enabled) return;

    const times = [
      (id: 101, hour: 7, minute: 0, slot: 'morning', title: 'Morning Prayer • 7:00 AM', body: 'Tap to read today’s morning scripture and prayer.'),
      (id: 102, hour: 12, minute: 0, slot: 'noon', title: 'Noon Prayer • 12:00 PM', body: 'Tap to read today’s midday scripture and prayer.'),
      (id: 103, hour: 20, minute: 0, slot: 'evening', title: 'Evening Prayer • 8:00 PM', body: 'Tap to read today’s evening scripture and prayer.'),
    ];

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final canExact = (await androidImpl?.canScheduleExactNotifications()) ?? false;
    final scheduleMode = canExact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;

    final nowLocal = DateTime.now();
    for (final item in times) {
      // Use device's local regional DateTime, then convert to TZDateTime in UTC so regional offsets/DST are exact
      var localTarget = DateTime(nowLocal.year, nowLocal.month, nowLocal.day, item.hour, item.minute);
      if (!localTarget.isAfter(nowLocal)) {
        localTarget = localTarget.add(const Duration(days: 1));
      }
      final scheduledUtc = tz.TZDateTime.from(localTarget.toUtc(), tz.UTC);

      await _plugin.zonedSchedule(
        id: item.id,
        title: item.title,
        body: item.body,
        scheduledDate: scheduledUtc,
        notificationDetails: _bellDetails(),
        androidScheduleMode: scheduleMode,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: item.slot,
      );
    }
  }

  Future<void> stopRingingAndReschedule(int? notificationId) async {
    if (kIsWeb) return;
    if (notificationId != null) {
      await _plugin.cancel(id: notificationId);
    }
    await scheduleThreeDailyPrayers();
  }
}
