import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/accessibility/reduced_motion_controller.dart';
import 'core/accessibility/text_scale_controller.dart';
import 'core/auth/auth_controller.dart';
import 'core/constants/environment.dart';
import 'core/localization/locale_controller.dart';
import 'core/reminders/episode_reminder_controller.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'package:go_router/go_router.dart';
import 'core/notifications/local_notification_service.dart';
import 'core/notifications/remote_notification_service.dart';
import 'core/widgets/offline_banner.dart';
import 'router/app_router.dart';
import 'shared/widgets/startup_config_gate.dart';

class CineTrekkerApp extends ConsumerStatefulWidget {
  const CineTrekkerApp({super.key});

  @override
  ConsumerState<CineTrekkerApp> createState() => _CineTrekkerAppState();
}

class _CineTrekkerAppState extends ConsumerState<CineTrekkerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      LocalNotificationService.instance.setNotificationTapHandler(
        _openNotificationRoute,
      );
      unawaited(_syncRemotePushRegistration());
    });
  }

  Future<void> _syncRemotePushRegistration() async {
    if (!mounted) return;
    final session = ref.read(authControllerProvider).valueOrNull;
    final reminders = ref.read(episodeReminderControllerProvider);
    await RemoteNotificationService.instance.syncRegistration(
      accessToken: session?.accessToken,
      notificationsEnabled: reminders.preferences.enabled,
      refreshAccessToken: session == null
          ? null
          : () async {
              final refreshed = await ref
                  .read(authControllerProvider.notifier)
                  .refreshSession();
              return refreshed?.accessToken;
            },
    );
  }

  bool _openNotificationRoute(String? payload) {
    if (payload == null || payload.isEmpty) return false;
    final navContext = rootNavigatorKey.currentContext;
    if (navContext == null) return false;
    unawaited(GoRouter.of(navContext).push(payload));
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        Environment.hasRequiredRuntimeConfig) {
      LocalNotificationService.instance.setNotificationTapHandler(
        _openNotificationRoute,
      );
      unawaited(_syncRemotePushRegistration());
      ref.read(episodeReminderControllerProvider.notifier).refreshScheduling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LocalNotificationService.instance.setNotificationTapHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (previous, next) {
      final previousSession = previous?.valueOrNull;
      final currentSession = next.valueOrNull;
      if (previousSession != null &&
          (currentSession == null ||
              previousSession.user.id != currentSession.user.id)) {
        unawaited(
          RemoteNotificationService.instance.disableRegistration(
            accessToken: previousSession.accessToken,
          ),
        );
      }
      unawaited(_syncRemotePushRegistration());
    });
    ref.listen(episodeReminderControllerProvider, (previous, next) {
      if (previous?.preferences.enabled != next.preferences.enabled) {
        unawaited(_syncRemotePushRegistration());
      }
    });

    final themeStyle = ref.watch(themeControllerProvider);
    final textScaleStyle = ref.watch(textScaleControllerProvider);
    final fontSizeScale = ref.watch(fontSizeScaleControllerProvider);
    final reducedMotionStyle = ref.watch(reducedMotionControllerProvider);
    final localeStyle = ref.watch(localeControllerProvider);
    final locale = switch (localeStyle) {
      CineTrekkerLocaleStyle.system => null,
      CineTrekkerLocaleStyle.en => const Locale('en'),
      CineTrekkerLocaleStyle.ar => const Locale('ar'),
      CineTrekkerLocaleStyle.fr => const Locale('fr'),
      CineTrekkerLocaleStyle.es => const Locale('es'),
      CineTrekkerLocaleStyle.de => const Locale('de'),
      CineTrekkerLocaleStyle.tr => const Locale('tr'),
    };
    final router = ref.watch(appRouterProvider);
    final themeMode = switch (themeStyle) {
      CineTrekkerThemeStyle.system => ThemeMode.system,
      CineTrekkerThemeStyle.light => ThemeMode.light,
      CineTrekkerThemeStyle.dark => ThemeMode.dark,
      CineTrekkerThemeStyle.oled => ThemeMode.dark,
    };

    return StartupConfigGate(
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        title: 'CineTrekker',
        themeMode: themeMode,
        locale: locale,
        supportedLocales: const [
          Locale('en'),
          Locale('ar'),
          Locale('fr'),
          Locale('es'),
          Locale('de'),
          Locale('tr'),
        ],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light(),
        darkTheme: themeStyle == CineTrekkerThemeStyle.oled
            ? AppTheme.oled()
            : AppTheme.dark(),
        routerConfig: router,
        builder: (context, child) {
          Widget base = child ?? const SizedBox.shrink();
          final textScaleFactor = fontSizeScale != 1.0
              ? fontSizeScale
              : switch (textScaleStyle) {
                  CineTrekkerTextScaleStyle.system => null,
                  CineTrekkerTextScaleStyle.large => 1.15,
                  CineTrekkerTextScaleStyle.xLarge => 1.3,
                };

          if (textScaleFactor != null) {
            final mediaQuery = MediaQuery.of(context);
            base = MediaQuery(
              data: mediaQuery.copyWith(
                textScaler: TextScaler.linear(textScaleFactor),
              ),
              child: base,
            );
          }

          final mediaQuery = MediaQuery.of(context);
          base = MediaQuery(
            data: mediaQuery.copyWith(
              disableAnimations: mediaQuery.disableAnimations ||
                  reducedMotionStyle == CineTrekkerMotionStyle.reduced,
            ),
            child: base,
          );

          final colorScheme = Theme.of(context).colorScheme;
          final isDark = Theme.of(context).brightness == Brightness.dark;

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: colorScheme.surface,
              systemNavigationBarColor: colorScheme.surface,
              statusBarIconBrightness: isDark
                  ? Brightness.light
                  : Brightness.dark,
              systemNavigationBarIconBrightness: isDark
                  ? Brightness.light
                  : Brightness.dark,
              systemStatusBarContrastEnforced: false,
              systemNavigationBarContrastEnforced: false,
            ),
            child: Stack(
              children: [
                base,
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(bottom: false, child: OfflineBanner()),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
