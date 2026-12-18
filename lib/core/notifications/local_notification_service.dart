import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../reminders/episode_reminder_models.dart';

class ReminderScheduleResult {
  const ReminderScheduleResult({
    required this.initialized,
    required this.notificationsEnabled,
    required this.exactAlarmsAllowed,
    required this.requestedCount,
    required this.scheduledCount,
    required this.failedCount,
  });

  final bool initialized;
  final bool notificationsEnabled;
  final bool exactAlarmsAllowed;
  final int requestedCount;
  final int scheduledCount;
  final int failedCount;

  bool get isReady => initialized && notificationsEnabled && failedCount == 0;
  bool get usesInexactAndroidScheduling =>
      defaultTargetPlatform == TargetPlatform.android && !exactAlarmsAllowed;

  String? get userMessage {
    if (!initialized) {
      return 'Episode reminders could not be prepared. Try again later.';
    }
    if (!notificationsEnabled) {
      return 'Notifications are off for CineTrekker. Enable them in system settings to receive episode reminders.';
    }
    if (failedCount > 0) {
      return 'Some episode reminders could not be scheduled. Review the reminder settings and try again.';
    }
    if (usesInexactAndroidScheduling) {
      return 'Reminders are on, but Android may deliver them later because exact alarm access is off.';
    }
    return null;
  }
}

/// Service responsible for managing native operating system notifications
/// on Android (and cross-platform fallbacks) for upcoming TV episodes.
class LocalNotificationService {
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static final LocalNotificationService instance = LocalNotificationService();

  final FlutterLocalNotificationsPlugin _plugin;

  static const String episodeChannelId = 'episode_releases';
  static const String episodeChannelName = 'Episode & Release Reminders';
  static const String episodeChannelDesc =
      'Alerts for upcoming episodes and season releases of tracked TV series';
  static const int iosPendingNotificationLimit = 64;

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;
  Future<bool>? _initializationFuture;

  void Function(String? payload)? onNotificationTapped;
  bool Function(String? payload)? _notificationRouteHandler;
  String? _pendingRoute;
  String? get pendingRoute => _pendingRoute;

  /// Installs the app's navigation handler and drains a cold-start notification
  /// route once the router is ready.
  void setNotificationTapHandler(bool Function(String? payload)? handler) {
    _notificationRouteHandler = handler;
    _dispatchPendingRoute();
  }

  /// Generates a deterministic notification ID for a given showId.
  static int generateNotificationId(int showId) => showId.abs() % 1000000;

  /// Returns upcoming reminders in time order, capped to iOS's pending limit.
  static List<EpisodeReminderItem> selectRemindersForScheduling(
    List<EpisodeReminderItem> items, {
    required bool limitForIos,
  }) {
    final candidates =
        items.where((item) => item.isEnabled && item.isUpcoming).toList()
          ..sort((a, b) {
            final dateA = a.airDateTime ?? DateTime(9999);
            final dateB = b.airDateTime ?? DateTime(9999);
            return dateA.compareTo(dateB);
          });

    final ids = <int>{};
    final uniqueCandidates = candidates
        .where((item) => ids.add(generateNotificationId(item.showId)))
        .toList(growable: false);
    if (!limitForIos ||
        uniqueCandidates.length <= iosPendingNotificationLimit) {
      return uniqueCandidates;
    }
    return uniqueCandidates.take(iosPendingNotificationLimit).toList();
  }

  /// Adjusts a scheduled DateTime if it falls within configured quiet hours.
  static DateTime adjustForQuietHours(
    DateTime scheduled, {
    required bool quietHoursEnabled,
    required int quietHoursStart,
    required int quietHoursEnd,
  }) {
    if (!quietHoursEnabled) return scheduled;

    final hour = scheduled.hour;
    final isQuiet = quietHoursStart > quietHoursEnd
        ? (hour >= quietHoursStart || hour < quietHoursEnd)
        : (hour >= quietHoursStart && hour < quietHoursEnd);

    if (!isQuiet) return scheduled;

    // Push forward to the quietHoursEnd hour
    if (quietHoursStart > quietHoursEnd && hour >= quietHoursStart) {
      // Advance to tomorrow at quietHoursEnd
      final tomorrow = scheduled.add(const Duration(days: 1));
      return DateTime(
        tomorrow.year,
        tomorrow.month,
        tomorrow.day,
        quietHoursEnd,
        0,
      );
    } else {
      // Same day at quietHoursEnd
      return DateTime(
        scheduled.year,
        scheduled.month,
        scheduled.day,
        quietHoursEnd,
        0,
      );
    }
  }

  /// Calculates the exact scheduled target DateTime given release air date and preferences.
  static DateTime calculateScheduledDateTime({
    required DateTime airDate,
    required int leadDays,
    required int reminderHour,
    required bool quietHoursEnabled,
    required int quietHoursStart,
    required int quietHoursEnd,
  }) {
    final baseDate = airDate.subtract(Duration(days: leadDays));
    final initial = DateTime(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      reminderHour,
      0,
    );
    return adjustForQuietHours(
      initial,
      quietHoursEnabled: quietHoursEnabled,
      quietHoursStart: quietHoursStart,
      quietHoursEnd: quietHoursEnd,
    );
  }

  /// Initializes the local notification plugin and configures Android notification channels.
  Future<bool> initialize({
    void Function(String? payload)? onSelectNotification,
  }) {
    if (onSelectNotification != null) {
      onNotificationTapped = onSelectNotification;
    }
    final current = _initializationFuture;
    if (current != null) return current;

    final pending = _initialize();
    _initializationFuture = pending;
    return pending.then((initialized) {
      if (!initialized && identical(_initializationFuture, pending)) {
        _initializationFuture = null;
      }
      return initialized;
    });
  }

  Future<bool> _initialize() async {
    try {
      tz.initializeTimeZones();
      final timezone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezone.identifier));
    } catch (e) {
      debugPrint('[LocalNotifications] Device timezone setup failed: $e');
    }

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    try {
      final success = await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          _handleNotificationResponse(payload);
        },
      );

      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            episodeChannelId,
            episodeChannelName,
            description: episodeChannelDesc,
            importance: Importance.high,
          ),
        );
      }

      // Check if cold-started via a notification click
      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
        final payload = launchDetails.notificationResponse?.payload;
        if (payload != null && payload.isNotEmpty) {
          _pendingRoute = payload;
          _dispatchPendingRoute();
        }
      }

      _isInitialized = success ?? true;
      return _isInitialized;
    } catch (e) {
      debugPrint('[LocalNotifications] Plugin init failed: $e');
      return false;
    }
  }

  void _handleNotificationResponse(String? payload) {
    if (payload == null || payload.trim().isEmpty) return;
    _pendingRoute = payload;
    _dispatchPendingRoute();
  }

  /// Queues a route opened from a remote notification until GoRouter is ready.
  void handleExternalNotificationTap(String? payload) {
    _handleNotificationResponse(payload);
  }

  void _dispatchPendingRoute() {
    final route = _pendingRoute;
    if (route == null || route.isEmpty) return;

    final routeHandler = _notificationRouteHandler;
    if (routeHandler != null) {
      if (routeHandler(route)) _pendingRoute = null;
      return;
    }

    final legacyHandler = onNotificationTapped;
    if (legacyHandler == null) return;
    _pendingRoute = null;
    legacyHandler(route);
  }

  /// Consumes and clears any pending route resulting from a notification tap.
  String? consumePendingRoute() {
    final route = _pendingRoute;
    _pendingRoute = null;
    return route;
  }

  /// Requests the POST_NOTIFICATIONS permission on Android 13+ (API 33+).
  Future<bool> requestPermission() async {
    try {
      if (!await initialize()) return false;
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin != null) {
        final granted = await androidPlugin.requestNotificationsPermission();
        return granted ?? false;
      }
      final iosPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (iosPlugin != null) {
        final granted = await iosPlugin.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
      return false;
    } catch (e) {
      debugPrint('[LocalNotifications] Request permission failed: $e');
      return false;
    }
  }

  /// Checks or requests Android's special exact-alarm access.
  ///
  /// Notifications still use an inexact schedule if the user declines.
  Future<bool> requestExactAlarmPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      if (!await initialize()) return false;
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin == null) return false;
      final canSchedule = await androidPlugin.canScheduleExactNotifications();
      if (canSchedule == true) return true;
      await androidPlugin.requestExactAlarmsPermission();
      return await androidPlugin.canScheduleExactNotifications() ?? false;
    } catch (e) {
      debugPrint(
        '[LocalNotifications] Exact alarm permission request failed: $e',
      );
      return false;
    }
  }

  Future<bool> canScheduleExactAlarms() async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      if (!await initialize()) return false;
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await androidPlugin?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Checks if notifications are currently enabled for this app.
  Future<bool> areNotificationsEnabled() async {
    try {
      if (!await initialize()) return false;
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin != null) {
        final enabled = await androidPlugin.areNotificationsEnabled();
        return enabled ?? false;
      }
      final iosPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (iosPlugin != null) {
        final permissions = await iosPlugin.checkPermissions();
        return permissions?.isEnabled ?? false;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Schedules an OS notification for an upcoming episode.
  Future<bool> scheduleEpisodeReminder({
    required EpisodeReminderItem item,
    int leadDays = 0,
    int reminderHour = 9,
    bool quietHoursEnabled = false,
    int quietHoursStart = 22,
    int quietHoursEnd = 8,
    bool? exactAlarmsAllowed,
    bool? notificationsEnabled,
  }) async {
    if (!await initialize()) return false;
    final permissionIsGranted =
        notificationsEnabled ?? await areNotificationsEnabled();
    if (!permissionIsGranted) return false;
    final airDate = item.airDateTime;
    if (airDate == null) return false;

    final scheduled = calculateScheduledDateTime(
      airDate: airDate,
      leadDays: leadDays,
      reminderHour: reminderHour,
      quietHoursEnabled: quietHoursEnabled,
      quietHoursStart: quietHoursStart,
      quietHoursEnd: quietHoursEnd,
    );

    if (scheduled.isBefore(DateTime.now())) {
      return false;
    }

    final id = generateNotificationId(item.showId);
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final pending = await _plugin.pendingNotificationRequests();
        final alreadyScheduled = pending.any(
          (notification) => notification.id == id,
        );
        if (!alreadyScheduled &&
            pending.length >= iosPendingNotificationLimit) {
          return false;
        }
      }

      final tzScheduled = tz.TZDateTime.from(scheduled, tz.local);
      final canUseExactAlarms =
          exactAlarmsAllowed ?? await canScheduleExactAlarms();
      final title = '${item.showName} airs ${item.isToday ? "today" : "soon"}!';
      final body = item.episodeName != null && item.episodeName!.isNotEmpty
          ? '${item.episodeName} airs on ${item.airDate}'
          : 'New episode airs on ${item.airDate}';

      const androidDetails = AndroidNotificationDetails(
        episodeChannelId,
        episodeChannelName,
        channelDescription: episodeChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      );
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
      );
      const details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tzScheduled,
        notificationDetails: details,
        androidScheduleMode: scheduleModeForExactAlarmAccess(canUseExactAlarms),
        payload: '/tv/${item.showId}',
      );
      return true;
    } catch (e) {
      debugPrint('[LocalNotifications] Scheduling failed: $e');
      return false;
    }
  }

  @visibleForTesting
  static AndroidScheduleMode scheduleModeForExactAlarmAccess(bool allowed) =>
      allowed
      ? AndroidScheduleMode.exactAllowWhileIdle
      : AndroidScheduleMode.inexactAllowWhileIdle;

  /// Cancels an existing notification for a given showId.
  Future<void> cancelReminder(int showId) async {
    try {
      await _plugin.cancel(id: generateNotificationId(showId));
    } catch (_) {}
  }

  /// Cancels all scheduled local notifications.
  Future<void> cancelAllReminders() async {
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

  /// Cancels and synchronizes scheduled notifications for all active upcoming shows.
  Future<ReminderScheduleResult> syncReminders({
    required List<EpisodeReminderItem> items,
    required int leadDays,
    required int reminderHour,
    required bool quietHoursEnabled,
    required int quietHoursStart,
    required int quietHoursEnd,
  }) async {
    final initialized = await initialize();
    if (!initialized) {
      return const ReminderScheduleResult(
        initialized: false,
        notificationsEnabled: false,
        exactAlarmsAllowed: false,
        requestedCount: 0,
        scheduledCount: 0,
        failedCount: 0,
      );
    }
    final notificationsEnabled = await areNotificationsEnabled();
    final exactAlarmsAllowed = await canScheduleExactAlarms();
    if (!notificationsEnabled) {
      await cancelAllReminders();
      return ReminderScheduleResult(
        initialized: true,
        notificationsEnabled: false,
        exactAlarmsAllowed: exactAlarmsAllowed,
        requestedCount: 0,
        scheduledCount: 0,
        failedCount: 0,
      );
    }

    await cancelAllReminders();
    final candidates = selectRemindersForScheduling(
      items,
      limitForIos: defaultTargetPlatform == TargetPlatform.iOS,
    );
    var scheduledCount = 0;
    var failedCount = 0;
    for (final item in candidates) {
      final scheduled = await scheduleEpisodeReminder(
        item: item,
        leadDays: leadDays,
        reminderHour: reminderHour,
        quietHoursEnabled: quietHoursEnabled,
        quietHoursStart: quietHoursStart,
        quietHoursEnd: quietHoursEnd,
        exactAlarmsAllowed: exactAlarmsAllowed,
        notificationsEnabled: true,
      );
      if (scheduled) {
        scheduledCount++;
      } else {
        failedCount++;
      }
    }
    return ReminderScheduleResult(
      initialized: true,
      notificationsEnabled: true,
      exactAlarmsAllowed: exactAlarmsAllowed,
      requestedCount: candidates.length,
      scheduledCount: scheduledCount,
      failedCount: failedCount,
    );
  }

  /// Posts an immediate test notification to verify sound, icon, and channel setup.
  Future<bool> showImmediateNotification({
    required String title,
    required String body,
    String? payload,
    int notificationId = 999999,
  }) async {
    try {
      if (!await initialize()) return false;
      if (!await areNotificationsEnabled()) return false;
      const androidDetails = AndroidNotificationDetails(
        episodeChannelId,
        episodeChannelName,
        channelDescription: episodeChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      );
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
      );
      const details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      await _plugin.show(
        id: notificationId,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload,
      );
      return true;
    } catch (e) {
      debugPrint('[LocalNotifications] Immediate show failed: $e');
      return false;
    }
  }
}
