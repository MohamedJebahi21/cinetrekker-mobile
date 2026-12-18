import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/accessibility/text_scale_controller.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/content_safety/content_safety_controller.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/motion/haptic_service.dart';
import '../../../core/reminders/episode_reminder_controller.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/export/data_export_service.dart';
import '../../../core/notifications/local_notification_service.dart';
import '../../../core/updates/app_update_controller.dart';
import '../../../core/updates/app_update_modal.dart';
import '../../collections/data/collections_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/presentation/profile_controller.dart';
import '../../social/data/social_repository.dart';
import '../../watchlist/data/user_library_repository.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  String _maturityRating = 'none';
  bool _showAge = false;
  bool _adultContentEnabled = false;
  bool _strictFilteringEnabled = true;
  bool _moderateFilteringEnabled = false;
  bool _loadedFromProfile = false;
  String? _syncedSafetySignature;
  bool _isExportingData = false;
  bool _isDeletingData = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(profileControllerProvider.notifier).load();
    });
  }

  void _syncFromProfile(UserProfileData? profile) {
    if (profile == null || _loadedFromProfile) {
      return;
    }

    _maturityRating = profile.maturityRating;
    _showAge = profile.showAge;
    _adultContentEnabled = profile.adultContentEnabled;
    _strictFilteringEnabled = profile.strictFilteringEnabled;
    _moderateFilteringEnabled = profile.moderateFilteringEnabled;
    _loadedFromProfile = true;
  }

  void _syncFromSafety(CineTrekkerContentSafety safety) {
    final signature =
        '${safety.maturityRating}:${safety.showAge}:${safety.adultContentEnabled}:${safety.strictFilteringEnabled}:${safety.moderateFilteringEnabled}';
    if (_syncedSafetySignature == signature) {
      return;
    }

    _maturityRating = safety.maturityRating;
    _showAge = safety.showAge;
    _adultContentEnabled = safety.adultContentEnabled;
    _strictFilteringEnabled = safety.strictFilteringEnabled;
    _moderateFilteringEnabled = safety.moderateFilteringEnabled;
    _syncedSafetySignature = signature;
  }

  Future<Map<String, dynamic>> _buildExportPayload({
    required String themeMode,
    required String textScaleMode,
    required double fontSizeScale,
  }) async {
    final authState = ref.read(authControllerProvider);
    final session = authState.valueOrNull;
    final profileRepo = ref.read(profileRepositoryProvider);
    final collectionsRepo = ref.read(collectionsRepositoryProvider);
    final socialRepo = ref.read(socialRepositoryProvider);
    final libraryRepo = ref.read(userLibraryRepositoryProvider);
    final safetyState = ref.read(contentSafetyControllerProvider);
    final profileState = ref.read(profileControllerProvider);
    final profile =
        profileState.profile ??
        (profileRepo == null ? null : await profileRepo.loadProfile());

    final watchlist = await libraryRepo.getWatchlist();
    final watched = await libraryRepo.getWatched();
    final followedShows = await libraryRepo.getFollowedShows();
    final watchedEpisodes = await libraryRepo.getWatchedEpisodes();
    final collections = await collectionsRepo.loadCollections();
    final notifications = await socialRepo.getNotifications();

    return <String, dynamic>{
      'exportedAt': DateTime.now().toIso8601String(),
      'app': 'CineTrekker',
      'version': 'settings-export-v1',
      'account': session == null
          ? <String, dynamic>{'userId': 'guest', 'email': null}
          : <String, dynamic>{
              'userId': session.user.id,
              'email': session.user.email,
            },
      'settings': <String, dynamic>{
        'theme': themeMode,
        'textScale': textScaleMode,
        'fontSizeScale': fontSizeScale,
      },
      'profile': profile?.toJson(session?.user.id ?? ''),
      'contentSafety': <String, dynamic>{
        'maturityRating': profile?.maturityRating ?? safetyState.maturityRating,
        'showAge': profile?.showAge ?? safetyState.showAge,
        'adultContentEnabled':
            profile?.adultContentEnabled ?? safetyState.adultContentEnabled,
        'strictFilteringEnabled':
            profile?.strictFilteringEnabled ??
            safetyState.strictFilteringEnabled,
        'moderateFilteringEnabled':
            profile?.moderateFilteringEnabled ??
            safetyState.moderateFilteringEnabled,
      },
      'watchlist': watchlist
          .map((item) => item.toJson())
          .toList(growable: false),
      'watched': watched.map((item) => item.toJson()).toList(growable: false),
      'followedShows': followedShows
          .map((item) => item.toJson())
          .toList(growable: false),
      'watchedEpisodes': watchedEpisodes
          .map((item) => item.toJson())
          .toList(growable: false),
      'collections': collections
          .map(
            (collection) => <String, dynamic>{
              'id': collection.id,
              'name': collection.name,
              'description': collection.description,
              'itemCount': collection.itemCount,
              'createdAt': collection.createdAt,
              'updatedAt': collection.updatedAt,
            },
          )
          .toList(growable: false),
      'notifications': notifications
          .map(
            (item) => <String, dynamic>{
              'id': item.id,
              'type': item.type,
              'message': item.message,
              'movieId': item.movieId,
              'isRead': item.isRead,
              'createdAt': item.createdAt.toIso8601String(),
            },
          )
          .toList(growable: false),
      'favorites': profile?.favoriteTitles ?? const <String>[],
      'hiddenRecommendations': const <dynamic>[],
    };
  }

  Future<void> _showExportDataDialog() async {
    setState(() => _isExportingData = true);
    final l10n = ref.read(appLocalizationsProvider);
    try {
      final themeStyle = ref.read(themeControllerProvider);
      final textScaleStyle = ref.read(textScaleControllerProvider);
      final fontSizeScale = ref.read(fontSizeScaleControllerProvider);
      final libraryRepo = ref.read(userLibraryRepositoryProvider);
      final payload = await _buildExportPayload(
        themeMode: themeStyle.name,
        textScaleMode: textScaleStyle.name,
        fontSizeScale: fontSizeScale,
      );
      final jsonString = const JsonEncoder.withIndent('  ').convert(payload);
      final watched = await libraryRepo.getWatched();
      final watchlist = await libraryRepo.getWatchlist();
      if (!mounted) return;

      final theme = Theme.of(context);
      const exportService = DataExportService();
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: theme.colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetCtx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.translate('settings_export_dialog_title'),
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.translate('settings_export_dialog_intro'),
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                _exportOptionCard(
                  theme: theme,
                  icon: Icons.data_object_rounded,
                  title: l10n.translate('settings_export_json_backup'),
                  description: l10n.translate(
                    'settings_export_json_description',
                  ),
                  action: FilledButton.icon(
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      try {
                        await exportService.exportAndShareJson(
                          payload: payload,
                        );
                      } catch (_) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                l10n.translate('settings_json_share_failed'),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.share_rounded, size: 16),
                    label: Text(l10n.translate('settings_share_or_save')),
                  ),
                  trailing: TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: jsonString));
                      if (sheetCtx.mounted) {
                        Navigator.pop(sheetCtx);
                      }
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              l10n.translate('settings_json_copied'),
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(l10n.translate('settings_copy')),
                  ),
                ),
                const SizedBox(height: 12),
                _exportOptionCard(
                  theme: theme,
                  icon: Icons.table_chart_rounded,
                  title: l10n.translate('settings_export_csv_title'),
                  description: l10n
                      .translate('settings_export_csv_description', {
                        'watched': '${watched.length}',
                        'watchlist': '${watchlist.length}',
                      }),
                  action: FilledButton.icon(
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      try {
                        await exportService.exportAndShareLetterboxdCsv(
                          watched: watched,
                          watchlist: watchlist,
                        );
                      } catch (_) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                l10n.translate('settings_csv_export_failed'),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.ios_share_rounded, size: 16),
                    label: Text(l10n.translate('settings_export_csv_button')),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.translate('settings_export_failed'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isExportingData = false);
    }
  }

  Widget _exportOptionCard({
    required ThemeData theme,
    required IconData icon,
    required String title,
    required String description,
    required Widget action,
    Widget? trailing,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: theme.colorScheme.primary, size: 21),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            description,
            style: GoogleFonts.dmSans(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [action, if (trailing != null) trailing],
          ),
        ],
      ),
    );
  }

  Future<void> _showDeleteAccountConfirmationDialog() async {
    final session = ref.read(authControllerProvider).valueOrNull;
    final isGuest = session == null;
    final theme = Theme.of(context);
    final l10n = ref.read(appLocalizationsProvider);
    var confirmationInput = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final canDelete =
              isGuest || confirmationInput.trim().toUpperCase() == 'DELETE';
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              l10n.translate(
                isGuest
                    ? 'clear_local_data_question'
                    : 'delete_account_data_question',
              ),
              style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isGuest
                        ? l10n.translate('clear_local_data_summary')
                        : l10n.translate('delete_account_data_summary'),
                    style: GoogleFonts.dmSans(fontSize: 13),
                  ),
                  if (!isGuest) ...[
                    const SizedBox(height: 12),
                    _deletionBullet(l10n.translate('delete_profile_library')),
                    _deletionBullet(
                      l10n.translate('delete_collections_tracking'),
                    ),
                    _deletionBullet(l10n.translate('delete_comments_social')),
                    const SizedBox(height: 16),
                    Text(
                      l10n.translate('type_delete_to_confirm'),
                      style: GoogleFonts.dmSans(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      autofocus: true,
                      decoration: const InputDecoration(
                        hintText: 'DELETE',
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (value) =>
                          setDialogState(() => confirmationInput = value),
                    ),
                  ],
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () => launchUrl(
                      Uri.parse('https://cinetrekker.vercel.app/privacy'),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(
                      l10n.translate('delete_identity_help'),
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: Text(l10n.translate('cancel')),
              ),
              FilledButton(
                onPressed: canDelete
                    ? () => Navigator.pop(dialogCtx, true)
                    : null,
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                ),
                child: Text(
                  isGuest
                      ? l10n.translate('clear_device_data')
                      : l10n.translate('delete_app_data'),
                ),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed == true && mounted) await _deleteAccountData();
  }

  Widget _deletionBullet(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('• '),
        Expanded(child: Text(text, style: GoogleFonts.dmSans(fontSize: 12))),
      ],
    ),
  );

  Future<void> _deleteAccountData() async {
    setState(() => _isDeletingData = true);
    try {
      final session = ref.read(authControllerProvider).valueOrNull;
      final libraryRepo = ref.read(userLibraryRepositoryProvider);
      await libraryRepo.clearLocalData();
      await ref
          .read(contentSafetyControllerProvider.notifier)
          .clearPreferences();
      await LocalNotificationService.instance.cancelAllReminders();
      if (session != null) {
        final profileRepo = ref.read(profileRepositoryProvider);
        await Future.wait<void>([
          profileRepo?.deleteProfile() ?? Future<void>.value(),
          ref.read(collectionsRepositoryProvider).deleteAccountData(),
          ref.read(socialRepositoryProvider).deleteAccountData(),
          libraryRepo.deleteAccountData(),
        ]);
        await ref.read(authControllerProvider.notifier).signOut();
      }
      await DataExportService.clearTemporaryExports();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ref
                .read(appLocalizationsProvider)
                .translate(
                  session == null
                      ? 'local_data_cleared_notice'
                      : 'app_data_deleted_notice',
                ),
          ),
        ),
      );
      if (session != null) {
        context.go('/auth');
      }
    } catch (_) {
      if (mounted) {
        final l10n = ref.read(appLocalizationsProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.translate('data_deletion_incomplete'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isDeletingData = false);
    }
  }

  BoxDecoration _glassCard(ThemeData theme, bool isDark) {
    return BoxDecoration(
      color: theme.cardTheme.color ?? theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.04),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  String? _localizedReminderResultMessage(
    ReminderScheduleResult result,
    AppLocalizations localizations,
  ) {
    if (!result.initialized) {
      return localizations.translate('reminder_prepare_failed');
    }
    if (!result.notificationsEnabled) {
      return localizations.translate('reminder_notifications_disabled');
    }
    if (result.failedCount > 0) {
      return localizations.translate('reminder_schedule_partial');
    }
    if (result.usesInexactAndroidScheduling) {
      return localizations.translate('reminder_inexact_android');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = ref.watch(appLocalizationsProvider);
    final themeStyle = ref.watch(themeControllerProvider);
    final textScaleStyle = ref.watch(textScaleControllerProvider);
    final fontSizeScale = ref.watch(fontSizeScaleControllerProvider);
    final localeStyle = ref.watch(localeControllerProvider);
    final safetyState = ref.watch(contentSafetyControllerProvider);
    final authState = ref.watch(authControllerProvider);
    final session = authState.valueOrNull;
    final notifier = ref.read(authControllerProvider.notifier);
    final themeNotifier = ref.read(themeControllerProvider.notifier);
    final textScaleNotifier = ref.read(textScaleControllerProvider.notifier);
    final fontSizeScaleNotifier = ref.read(
      fontSizeScaleControllerProvider.notifier,
    );
    final localeNotifier = ref.read(localeControllerProvider.notifier);
    final safetyNotifier = ref.read(contentSafetyControllerProvider.notifier);
    final profileState = ref.watch(profileControllerProvider);
    final profileNotifier = ref.read(profileControllerProvider.notifier);
    final reminderState = ref.watch(episodeReminderControllerProvider);
    final reminderScheduleResult = reminderState.schedulingResult;
    final reminderWarning = reminderScheduleResult == null
        ? null
        : _localizedReminderResultMessage(reminderScheduleResult, l10n);
    final String reminderScheduleStatus;
    if (!reminderState.preferences.enabled) {
      reminderScheduleStatus = l10n.translate('episode_reminders_off');
    } else if (reminderScheduleResult == null) {
      reminderScheduleStatus = l10n.translate(
        'checking_notifications_episodes',
      );
    } else if (!reminderScheduleResult.notificationsEnabled) {
      reminderScheduleStatus =
          reminderWarning ?? l10n.translate('notifications_unavailable');
    } else if (reminderState.reminders.isEmpty) {
      reminderScheduleStatus = l10n.translate('no_upcoming_air_dates');
    } else {
      final scheduledCount = l10n.translate('upcoming_alerts_count', {
        'scheduled': '${reminderScheduleResult.scheduledCount}',
        'requested': '${reminderScheduleResult.requestedCount}',
      });
      reminderScheduleStatus = reminderWarning == null
          ? scheduledCount
          : '$scheduledCount $reminderWarning';
    }
    final reminderLeadTiming = switch (reminderState.preferences.leadDays) {
      1 => l10n.translate('reminder_one_day_before'),
      2 => l10n.translate('reminder_two_days_before'),
      _ => l10n.translate('reminder_on_day'),
    };
    final updateState = ref.watch(appUpdateControllerProvider);
    final updateNotifier = ref.read(appUpdateControllerProvider.notifier);
    _syncFromProfile(profileState.profile);
    _syncFromSafety(safetyState);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.translate('settings'),
          style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Section: Theme
          Text(
            l10n.translate('theme'),
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondary,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.colorScheme.outlineVariant,
                width: 1,
              ),
            ),
            child: Row(
              children:
                  [
                    CineTrekkerThemeStyle.system,
                    CineTrekkerThemeStyle.light,
                    CineTrekkerThemeStyle.dark,
                    CineTrekkerThemeStyle.oled,
                  ].map((style) {
                    final isActive = themeStyle == style;
                    final label = switch (style) {
                      CineTrekkerThemeStyle.system => 'System',
                      CineTrekkerThemeStyle.light => 'Light',
                      CineTrekkerThemeStyle.dark => 'Dark',
                      CineTrekkerThemeStyle.oled => 'OLED',
                    };
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          Haptics.toggleChange();
                          themeNotifier.setTheme(style);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: isActive
                                ? (isDark
                                      ? theme.cardTheme.color
                                      : Colors.white)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: isActive
                                ? [
                                    BoxShadow(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.08),
                                      blurRadius: 2,
                                      offset: const Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: Text(
                              label,
                              style: GoogleFonts.dmSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isActive
                                    ? theme.colorScheme.onSurface
                                    : theme.colorScheme.onSurface.withValues(
                                        alpha: 0.72,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ),
          const SizedBox(height: 24),

          // Section: Language
          Text(
            l10n.translate('language'),
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<CineTrekkerLocaleStyle>(
            initialValue: localeStyle,
            style: GoogleFonts.dmSans(
              color: theme.colorScheme.onSurface,
              fontSize: 14,
            ),
            decoration: InputDecoration(
              labelText: l10n.translate('app_language'),
              labelStyle: GoogleFonts.dmSans(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
            items:
                [
                  (CineTrekkerLocaleStyle.system, 'System'),
                  (CineTrekkerLocaleStyle.en, 'English'),
                  (CineTrekkerLocaleStyle.ar, 'Arabic'),
                  (CineTrekkerLocaleStyle.fr, 'French'),
                  (CineTrekkerLocaleStyle.es, 'Spanish'),
                  (CineTrekkerLocaleStyle.de, 'German'),
                  (CineTrekkerLocaleStyle.tr, 'Turkish'),
                ].map((entry) {
                  return DropdownMenuItem(
                    value: entry.$1,
                    child: Text(
                      entry.$2,
                      style: GoogleFonts.dmSans(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  );
                }).toList(),
            onChanged: (value) {
              if (value != null) {
                localeNotifier.setLocale(value);
              }
            },
          ),
          const SizedBox(height: 8),
          Text(
            l10n.translate('settings_rtl_note'),
            style: GoogleFonts.dmSans(
              fontSize: 12,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 24),

          // Section: Accessibility
          Semantics(
            header: true,
            child: Text(
              l10n.translate('accessibility'),
              style: GoogleFonts.spaceGrotesk(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Quick Presets
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondary,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.colorScheme.outlineVariant,
                width: 1,
              ),
            ),
            child: Row(
              children:
                  [
                    (CineTrekkerTextScaleStyle.system, 'System', 1.0),
                    (CineTrekkerTextScaleStyle.large, 'Large', 1.15),
                    (CineTrekkerTextScaleStyle.xLarge, 'Extra Large', 1.30),
                  ].map((entry) {
                    final style = entry.$1;
                    final label = entry.$2;
                    final targetScale = entry.$3;
                    final isActive =
                        (fontSizeScale - targetScale).abs() < 0.03 ||
                        (fontSizeScale == 1.0 && textScaleStyle == style);

                    return Expanded(
                      child: Semantics(
                        button: true,
                        selected: isActive,
                        label:
                            '$label font preset (${(targetScale * 100).round()}%)',
                        child: GestureDetector(
                          onTap: () {
                            Haptics.toggleChange();
                            textScaleNotifier.setScale(style);
                            fontSizeScaleNotifier.setScale(targetScale);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? (isDark
                                        ? theme.cardTheme.color
                                        : Colors.white)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: isActive
                                  ? [
                                      BoxShadow(
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.08),
                                        blurRadius: 2,
                                        offset: const Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Center(
                              child: Text(
                                label,
                                style: GoogleFonts.dmSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isActive
                                      ? theme.colorScheme.onSurface
                                      : theme.colorScheme.onSurface.withValues(
                                          alpha: 0.72,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ),
          const SizedBox(height: 12),

          // Continuous Slider Card (0.85× - 1.30×)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _glassCard(theme, isDark),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.format_size_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.translate('text_scaling'),
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${(fontSizeScale * 100).round()}% (${fontSizeScale.toStringAsFixed(2)}×)',
                            style: GoogleFonts.dmSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        if ((fontSizeScale - 1.0).abs() > 0.01) ...[
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () {
                              Haptics.light();
                              fontSizeScaleNotifier.reset();
                              textScaleNotifier.setScale(
                                CineTrekkerTextScaleStyle.system,
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                l10n.translate('reset'),
                                style: GoogleFonts.dmSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Semantics(
                  label: l10n.translate('text_scaling'),
                  value: '${(fontSizeScale * 100).round()}%',
                  increasedValue:
                      '${((fontSizeScale + 0.05).clamp(0.85, 1.30) * 100).round()}%',
                  decreasedValue:
                      '${((fontSizeScale - 0.05).clamp(0.85, 1.30) * 100).round()}%',
                  child: Slider(
                    value: fontSizeScale.clamp(0.85, 1.30),
                    min: 0.85,
                    max: 1.30,
                    divisions: 9,
                    label: '${(fontSizeScale * 100).round()}%',
                    onChanged: (newVal) {
                      final rounded = (newVal * 100).round() / 100.0;
                      if ((rounded - fontSizeScale).abs() > 0.02) {
                        Haptics.selection();
                      }
                      fontSizeScaleNotifier.setScale(rounded);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "0.85× ${l10n.translate('settings_compact')}",
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.72,
                          ),
                        ),
                      ),
                      Text(
                        "1.00× ${l10n.translate('settings_normal')}",
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          fontWeight: (fontSizeScale - 1.0).abs() < 0.02
                              ? FontWeight.w700
                              : FontWeight.normal,
                          color: (fontSizeScale - 1.0).abs() < 0.02
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.72,
                                ),
                        ),
                      ),
                      Text(
                        "1.30× ${l10n.translate('a11y_large')}",
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.72,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Live sample preview box
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? theme.colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.4,
                          )
                        : theme.colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  ),
                  child: MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(fontSizeScale)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                l10n.translate('settings_live_preview'),
                                style: GoogleFonts.dmSans(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Interstellar (2014)',
                                style: GoogleFonts.spaceGrotesk(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.translate('settings_font_preview_description'),
                          style: GoogleFonts.dmSans(
                            fontSize: 12,
                            height: 1.35,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.70,
                            ),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section: Account
          Text(
            l10n.translate('settings_account_heading'),
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _glassCard(theme, isDark),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.person_rounded,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session?.user.displayName ??
                            l10n.translate('settings_not_signed_in'),
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        session?.user.email ??
                            l10n.translate('settings_no_active_session'),
                        style: GoogleFonts.dmSans(
                          fontSize: 13,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.72,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (session != null)
            FilledButton.icon(
              onPressed: authState.isLoading ? null : () => notifier.signOut(),
              icon: authState.isLoading
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout_rounded, size: 18),
              label: Text(
                l10n.translate('sign_out'),
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.secondary,
                foregroundColor: theme.colorScheme.onSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
            )
          else
            FilledButton.icon(
              onPressed: () => context.push('/auth'),
              icon: const Icon(Icons.login_rounded, size: 18),
              label: Text(
                l10n.translate('settings_sign_in'),
                style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          const SizedBox(height: 24),

          Text(
            l10n.translate('episode_reminders_heading'),
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: _glassCard(theme, isDark),
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value:
                      reminderState.preferences.enabled &&
                      (reminderState.schedulingResult == null ||
                          (reminderState
                                  .schedulingResult!
                                  .notificationsEnabled &&
                              reminderState.schedulingResult!.failedCount ==
                                  0)),
                  onChanged: (value) async {
                    final result = await ref
                        .read(episodeReminderControllerProvider.notifier)
                        .toggleGlobal(value);
                    if (value && context.mounted) {
                      final message =
                          _localizedReminderResultMessage(result, l10n) ??
                          l10n.translate('reminders_scheduled_count', {
                            'count': '${result.scheduledCount}',
                          });
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(message)));
                    }
                  },
                  title: Text(
                    l10n.translate('episode_release_reminders'),
                    style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    l10n.translate('episode_reminders_description'),
                    style: GoogleFonts.dmSans(fontSize: 12),
                  ),
                ),
                if (reminderState.preferences.enabled) ...[
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.translate('lead_timing'),
                      style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('notify_timing', {
                        'timing': reminderLeadTiming,
                      }),
                      style: GoogleFonts.dmSans(fontSize: 12),
                    ),
                    trailing: DropdownButton<int>(
                      value: reminderState.preferences.leadDays,
                      underline: const SizedBox.shrink(),
                      items: [
                        DropdownMenuItem(
                          value: 0,
                          child: Text(l10n.translate('reminder_on_day')),
                        ),
                        DropdownMenuItem(
                          value: 1,
                          child: Text(
                            l10n.translate('reminder_one_day_before'),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 2,
                          child: Text(
                            l10n.translate('reminder_two_days_before'),
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          ref
                              .read(episodeReminderControllerProvider.notifier)
                              .setLeadDays(value);
                        }
                      },
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.translate('alert_hour'),
                      style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('scheduled_at', {
                        'time':
                            '${reminderState.preferences.reminderHour.toString().padLeft(2, '0')}:00',
                      }),
                      style: GoogleFonts.dmSans(fontSize: 12),
                    ),
                    trailing: DropdownButton<int>(
                      value: reminderState.preferences.reminderHour,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 8, child: Text('08:00 AM')),
                        DropdownMenuItem(value: 9, child: Text('09:00 AM')),
                        DropdownMenuItem(value: 12, child: Text('12:00 PM')),
                        DropdownMenuItem(value: 18, child: Text('06:00 PM')),
                        DropdownMenuItem(value: 20, child: Text('08:00 PM')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          ref
                              .read(episodeReminderControllerProvider.notifier)
                              .setReminderHour(value);
                        }
                      },
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: reminderState.preferences.quietHoursEnabled,
                    onChanged: (value) => ref
                        .read(episodeReminderControllerProvider.notifier)
                        .toggleQuietHours(value),
                    title: Text(
                      l10n.translate('quiet_hours_label'),
                      style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('quiet_hours_description'),
                      style: GoogleFonts.dmSans(fontSize: 12),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.translate('upcoming_scheduled_alerts'),
                      style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      reminderScheduleStatus,
                      style: GoogleFonts.dmSans(fontSize: 12),
                    ),
                    trailing: Icon(
                      Icons.notifications_active_rounded,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      l10n.translate('test_notification_title'),
                      style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      l10n.translate('test_notification_description'),
                      style: GoogleFonts.dmSans(fontSize: 12),
                    ),
                    trailing: OutlinedButton.icon(
                      icon: const Icon(Icons.send_rounded, size: 16),
                      label: Text(l10n.translate('test_notification')),
                      onPressed: () async {
                        final sent = await ref
                            .read(episodeReminderControllerProvider.notifier)
                            .sendTestNotification();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                sent
                                    ? l10n.translate('test_notification_sent')
                                    : l10n.translate(
                                        'test_notification_failed',
                                      ),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section: App & updates
          Text(
            l10n.translate('settings_app_updates_heading'),
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _glassCard(theme, isDark),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        'assets/images/logo.png',
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CineTrekker',
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppConstants.fullVersion,
                            style: GoogleFonts.dmSans(
                              fontSize: 12.5,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.72,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (updateState.hasUpdate)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.15,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.3,
                            ),
                          ),
                        ),
                        child: Text(
                          l10n.translate('update_available_badge'),
                          style: GoogleFonts.dmSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                if (defaultTargetPlatform == TargetPlatform.iOS)
                  Text(
                    l10n.translate('settings_update_ios_note'),
                    style: GoogleFonts.dmSans(
                      fontSize: 13,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.65,
                      ),
                    ),
                  )
                else ...[
                  // Status message
                  if (updateState.isChecking) ...[
                    Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          l10n.translate('update_checking'),
                          style: GoogleFonts.dmSans(
                            fontSize: 13,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else if (updateState.hasUpdate) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.08,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.25,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.system_update_alt_rounded,
                                size: 16,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l10n.translate(
                                  'settings_update_version_available',
                                  {
                                    'version':
                                        updateState.updateInfo?.latestVersion ??
                                        l10n.translate('update_new_version'),
                                  },
                                ),
                                style: GoogleFonts.spaceGrotesk(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.translate('settings_update_available_body'),
                            style: GoogleFonts.dmSans(
                              fontSize: 12,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.75,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (updateState.isUpToDate) ...[
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.translate('settings_update_current'),
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              color: Colors.green.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else if (updateState.hasError) ...[
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.translate('settings_update_error'),
                            style: GoogleFonts.dmSans(
                              fontSize: 13,
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Text(
                      l10n.translate('settings_update_idle'),
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),

                  // Action buttons
                  Row(
                    children: [
                      if (updateState.hasUpdate) ...[
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () async {
                              Haptics.medium();
                              if (updateState.updateInfo?.apkDownloadUrl !=
                                  null) {
                                await updateNotifier.openDirectDownload();
                              } else {
                                await updateNotifier.openUpdatePage();
                              }
                            },
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: Text(l10n.translate('settings_update_now')),
                            style: FilledButton.styleFrom(
                              backgroundColor: theme.colorScheme.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: () => showAppUpdateModal(context, ref),
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            l10n.translate('settings_update_details'),
                          ),
                        ),
                      ] else ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: updateState.isChecking
                                ? null
                                : () async {
                                    Haptics.selection();
                                    final info = await updateNotifier
                                        .checkForUpdates(isManual: true);
                                    if (info != null &&
                                        !info.hasUpdate &&
                                        context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            l10n.translate(
                                              'update_up_to_date_body',
                                              {
                                                'version':
                                                    AppConstants.fullVersion,
                                              },
                                            ),
                                            style: GoogleFonts.dmSans(),
                                          ),
                                        ),
                                      );
                                    }
                                  },
                            icon: updateState.isChecking
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator.adaptive(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(
                              updateState.isChecking
                                  ? l10n.translate('update_checking')
                                  : l10n.translate('settings_check_updates'),
                              style: GoogleFonts.dmSans(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section: Data & Privacy
          Text(
            l10n.translate('settings_data_privacy_heading'),
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _glassCard(theme, isDark),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.translate('settings_export_description'),
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    height: 1.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.70),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _isExportingData ? null : _showExportDataDialog,
                  icon: _isExportingData
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.download_rounded, size: 18),
                  label: Text(
                    _isExportingData
                        ? l10n.translate('settings_export_preparing')
                        : l10n.translate('export_data'),
                    style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 16),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.4,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => context.push('/privacy'),
                      child: Text(
                        l10n.translate('settings_privacy_policy'),
                        style: GoogleFonts.dmSans(),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/feedback'),
                      child: Text(
                        l10n.translate('feedback_title'),
                        style: GoogleFonts.dmSans(),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/terms'),
                      child: Text(
                        l10n.translate('settings_terms_link'),
                        style: GoogleFonts.dmSans(),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/about'),
                      child: Text(
                        l10n.translate('about_title'),
                        style: GoogleFonts.dmSans(),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/cookies'),
                      child: Text(
                        l10n.translate('settings_cookie_policy'),
                        style: GoogleFonts.dmSans(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _isDeletingData
                      ? null
                      : _showDeleteAccountConfirmationDialog,
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.error.withValues(
                      alpha: 0.12,
                    ),
                    foregroundColor: theme.colorScheme.error,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: theme.colorScheme.error.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                  icon: _isDeletingData
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator.adaptive(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(
                    ref.watch(authControllerProvider).valueOrNull == null
                        ? l10n.translate('settings_clear_device')
                        : l10n.translate('settings_delete_account'),
                    style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.translate('settings_deletion_identity_note'),
                  style: GoogleFonts.dmSans(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Section: Privacy & Safety
          Text(
            l10n.translate('settings_privacy_safety_heading'),
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Form(
            key: _formKey,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: _glassCard(theme, isDark),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _maturityRating,
                      style: GoogleFonts.dmSans(
                        color: theme.colorScheme.onSurface,
                        fontSize: 14,
                      ),
                      decoration: InputDecoration(
                        labelText: l10n.translate('maturity_rating'),
                        labelStyle: GoogleFonts.dmSans(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.72,
                          ),
                        ),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'none',
                          child: Text(l10n.translate('settings_rating_none')),
                        ),
                        const DropdownMenuItem(value: 'g', child: Text('G')),
                        const DropdownMenuItem(value: 'pg', child: Text('PG')),
                        const DropdownMenuItem(
                          value: 'pg13',
                          child: Text('PG-13'),
                        ),
                        const DropdownMenuItem(value: 'r', child: Text('R')),
                        const DropdownMenuItem(
                          value: 'nc17',
                          child: Text('NC-17'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _maturityRating = value);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      value: _showAge,
                      onChanged: (value) => setState(() => _showAge = value),
                      activeThumbColor: theme.colorScheme.primary,
                      title: Text(
                        l10n.translate('settings_show_age_on_profile'),
                        style: GoogleFonts.dmSans(
                          fontSize: 14,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: _adultContentEnabled,
                      onChanged: (value) =>
                          setState(() => _adultContentEnabled = value),
                      activeThumbColor: theme.colorScheme.primary,
                      title: Text(
                        l10n.translate('settings_allow_adult_content'),
                        style: GoogleFonts.dmSans(
                          fontSize: 14,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: _strictFilteringEnabled,
                      onChanged: (value) =>
                          setState(() => _strictFilteringEnabled = value),
                      activeThumbColor: theme.colorScheme.primary,
                      title: Text(
                        l10n.translate('settings_strict_filtering'),
                        style: GoogleFonts.dmSans(
                          fontSize: 14,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: _moderateFilteringEnabled,
                      onChanged: (value) =>
                          setState(() => _moderateFilteringEnabled = value),
                      activeThumbColor: theme.colorScheme.primary,
                      title: Text(
                        l10n.translate('settings_moderate_filtering'),
                        style: GoogleFonts.dmSans(
                          fontSize: 14,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: profileState.isLoading
                            ? null
                            : () async {
                                final updatedSafety = CineTrekkerContentSafety(
                                  maturityRating: _maturityRating,
                                  showAge: _showAge,
                                  adultContentEnabled: _adultContentEnabled,
                                  strictFilteringEnabled:
                                      _strictFilteringEnabled,
                                  moderateFilteringEnabled:
                                      _moderateFilteringEnabled,
                                );

                                await safetyNotifier.setPreferences(
                                  updatedSafety,
                                );

                                if (session != null) {
                                  final profile =
                                      profileState.profile ??
                                      UserProfileData(
                                        userId: session.user.id,
                                        displayName: null,
                                        bio: null,
                                        avatarUrl: session.user.avatarUrl,
                                        isPublic: false,
                                        showWatchlist: true,
                                        showStats: true,
                                        allowRecommendations: true,
                                        showAge: false,
                                        favoriteGenres: const <int>[],
                                        favoriteTitles: const <String>[],
                                        maturityRating: 'none',
                                        adultContentEnabled: false,
                                        strictFilteringEnabled: true,
                                        moderateFilteringEnabled: false,
                                        createdAt: null,
                                        updatedAt: null,
                                      );

                                  await profileNotifier.saveProfile(
                                    profile.copyWith(
                                      maturityRating: _maturityRating,
                                      showAge: _showAge,
                                      adultContentEnabled: _adultContentEnabled,
                                      strictFilteringEnabled:
                                          _strictFilteringEnabled,
                                      moderateFilteringEnabled:
                                          _moderateFilteringEnabled,
                                    ),
                                  );
                                }
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          l10n.translate('settings_save_safety'),
                          style: GoogleFonts.dmSans(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
