import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/tv_tracking/presentation/tv_tracking_controller.dart';
import '../models/media_models.dart';
import '../notifications/local_notification_service.dart';
import 'episode_reminder_models.dart';
export 'episode_reminder_models.dart';
import 'episode_reminder_service.dart';

final localNotificationServiceProvider = Provider<LocalNotificationService>((
  ref,
) {
  return LocalNotificationService.instance;
});

final episodeReminderServiceProvider = Provider<EpisodeReminderService>((ref) {
  final notificationService = ref.watch(localNotificationServiceProvider);
  return EpisodeReminderService(notificationService: notificationService);
});

class EpisodeReminderState {
  const EpisodeReminderState({
    this.preferences = const EpisodeReminderPreference(),
    this.reminders = const <EpisodeReminderItem>[],
    this.isLoading = false,
    this.schedulingResult,
  });

  final EpisodeReminderPreference preferences;
  final List<EpisodeReminderItem> reminders;
  final bool isLoading;
  final ReminderScheduleResult? schedulingResult;

  List<EpisodeReminderItem> get activeReminders => reminders
      .where((r) => r.isEnabled && r.isUpcoming)
      .toList(growable: false);

  int get activeCount => activeReminders.length;

  bool isShowReminded(int showId) =>
      preferences.isShowEnabled(showId) &&
      reminders.any((r) => r.showId == showId && r.isEnabled && r.isUpcoming);

  EpisodeReminderState copyWith({
    EpisodeReminderPreference? preferences,
    List<EpisodeReminderItem>? reminders,
    bool? isLoading,
    ReminderScheduleResult? schedulingResult,
  }) {
    return EpisodeReminderState(
      preferences: preferences ?? this.preferences,
      reminders: reminders ?? this.reminders,
      isLoading: isLoading ?? this.isLoading,
      schedulingResult: schedulingResult ?? this.schedulingResult,
    );
  }
}

class EpisodeReminderController extends StateNotifier<EpisodeReminderState> {
  EpisodeReminderController(this._service, this._followedShows)
    : super(const EpisodeReminderState()) {
    _init();
  }

  final EpisodeReminderService _service;
  List<FollowedShowItem> _followedShows;
  Future<void> _syncQueue = Future<void>.value();

  Future<void> _init() async {
    state = state.copyWith(isLoading: true);
    final prefs = await _service.loadPreferences();
    final reminders = _service.computeReminders(
      followedShows: _followedShows,
      preferences: prefs,
    );
    state = state.copyWith(
      preferences: prefs,
      reminders: reminders,
      isLoading: false,
    );
    await _syncAndRecord();
  }

  Future<void> updateFollowedShows(List<FollowedShowItem> shows) async {
    _followedShows = shows;
    final reminders = _service.computeReminders(
      followedShows: _followedShows,
      preferences: state.preferences,
    );
    state = state.copyWith(reminders: reminders);
    await _syncAndRecord();
  }

  Future<ReminderScheduleResult> toggleGlobal(bool enabled) async {
    if (enabled) {
      final notificationsGranted = await requestNotificationPermissions();
      if (!notificationsGranted) {
        final updated = state.preferences.copyWith(enabled: false);
        await _service.savePreferences(updated);
        await _service.notificationService.cancelAllReminders();
        final reminders = _service.computeReminders(
          followedShows: _followedShows,
          preferences: updated,
        );
        const result = ReminderScheduleResult(
          initialized: true,
          notificationsEnabled: false,
          exactAlarmsAllowed: false,
          requestedCount: 0,
          scheduledCount: 0,
          failedCount: 0,
        );
        state = state.copyWith(
          preferences: updated,
          reminders: reminders,
          schedulingResult: result,
        );
        return result;
      }
      if (!await _service.notificationService.canScheduleExactAlarms()) {
        await _service.notificationService.requestExactAlarmPermission();
      }
    }

    final updated = state.preferences.copyWith(enabled: enabled);
    await _service.savePreferences(updated);
    final reminders = _service.computeReminders(
      followedShows: _followedShows,
      preferences: updated,
    );
    state = state.copyWith(preferences: updated, reminders: reminders);
    return _syncAndRecord();
  }

  Future<void> setLeadDays(int leadDays) async {
    final updated = state.preferences.copyWith(leadDays: leadDays);
    await _service.savePreferences(updated);
    state = state.copyWith(preferences: updated);
    await _syncAndRecord();
  }

  Future<void> setReminderHour(int reminderHour) async {
    final updated = state.preferences.copyWith(reminderHour: reminderHour);
    await _service.savePreferences(updated);
    state = state.copyWith(preferences: updated);
    await _syncAndRecord();
  }

  Future<void> toggleQuietHours(bool enabled) async {
    final updated = state.preferences.copyWith(quietHoursEnabled: enabled);
    await _service.savePreferences(updated);
    state = state.copyWith(preferences: updated);
    await _syncAndRecord();
  }

  Future<void> setQuietHours(int start, int end) async {
    final updated = state.preferences.copyWith(
      quietHoursStart: start,
      quietHoursEnd: end,
    );
    await _service.savePreferences(updated);
    state = state.copyWith(preferences: updated);
    await _syncAndRecord();
  }

  Future<void> toggleShowReminder(int showId) async {
    final currentMap = Map<int, bool>.from(state.preferences.showReminders);
    final currentlyEnabled = currentMap[showId] ?? true;
    currentMap[showId] = !currentlyEnabled;

    final updated = state.preferences.copyWith(showReminders: currentMap);
    await _service.savePreferences(updated);
    final reminders = _service.computeReminders(
      followedShows: _followedShows,
      preferences: updated,
    );
    state = state.copyWith(preferences: updated, reminders: reminders);

    await _syncAndRecord();
  }

  Future<void> refreshScheduling() async {
    await _syncAndRecord();
  }

  Future<ReminderScheduleResult> _syncAndRecord() {
    final completer = Completer<ReminderScheduleResult>();
    _syncQueue = _syncQueue.then((_) async {
      try {
        final result = await _service.syncScheduledNotifications(
          reminders: state.reminders,
          preferences: state.preferences,
        );
        state = state.copyWith(schedulingResult: result);
        completer.complete(result);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<bool> addToCalendar(EpisodeReminderItem item) async {
    return await _service.launchCalendarEvent(
      item,
      reminderHour: state.preferences.reminderHour,
    );
  }

  Future<bool> requestNotificationPermissions() async {
    return await _service.notificationService.requestPermission();
  }

  Future<bool> areNotificationsEnabled() async {
    return await _service.notificationService.areNotificationsEnabled();
  }

  Future<bool> sendTestNotification() async {
    return await _service.notificationService.showImmediateNotification(
      title: 'CineTrekker Notifications Active',
      body:
          'You will receive alerts when new episodes of your tracked TV series air.',
      payload: '/tv-tracking',
    );
  }
}

final episodeReminderControllerProvider =
    StateNotifierProvider<EpisodeReminderController, EpisodeReminderState>((
      ref,
    ) {
      final service = ref.watch(episodeReminderServiceProvider);
      final tvState = ref.read(tvTrackingControllerProvider);
      final controller = EpisodeReminderController(
        service,
        tvState.followedShows,
      );

      // Keep followed shows in sync
      ref.listen<TvTrackingState>(tvTrackingControllerProvider, (_, next) {
        unawaited(controller.updateFollowedShows(next.followedShows));
      });

      return controller;
    });
