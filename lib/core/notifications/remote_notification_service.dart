import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../constants/environment.dart';
import 'local_notification_service.dart';

/// Android FCM integration for notifications produced by the server.
///
/// The backend validates the Supabase access token and keeps the FCM token
/// private from all client-facing database queries.
class RemoteNotificationService {
  RemoteNotificationService({FirebaseMessaging? messaging})
    : _injectedMessaging = messaging;

  static final RemoteNotificationService instance = RemoteNotificationService();

  final FirebaseMessaging? _injectedMessaging;
  FirebaseMessaging get _messaging =>
      _injectedMessaging ?? FirebaseMessaging.instance;
  Future<bool>? _initialization;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;

  String? _accessToken;
  Future<String?> Function()? _refreshAccessToken;
  String? _registeredToken;
  bool _registrationEnabled = false;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> initialize() {
    if (!_isAndroid) return Future<bool>.value(false);
    final existing = _initialization;
    if (existing != null) return existing;
    final pending = _initialize();
    _initialization = pending;
    return pending.then((initialized) {
      if (!initialized && identical(_initialization, pending)) {
        _initialization = null;
      }
      return initialized;
    });
  }

  Future<bool> _initialize() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      await LocalNotificationService.instance.initialize();

      _foregroundSubscription ??= FirebaseMessaging.onMessage.listen(
        (message) => unawaited(_showForegroundMessage(message)),
      );
      _openedSubscription ??= FirebaseMessaging.onMessageOpenedApp.listen(
        _openMessageRoute,
      );

      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) _openMessageRoute(initialMessage);
      return true;
    } catch (error) {
      debugPrint(
        '[RemoteNotifications] Firebase setup unavailable: ${error.runtimeType}',
      );
      return false;
    }
  }

  /// Registers a device only after the user enabled episode reminders and
  /// signed in. Guests continue to receive the existing on-device reminders.
  Future<void> syncRegistration({
    required String? accessToken,
    required bool notificationsEnabled,
    required Future<String?> Function()? refreshAccessToken,
  }) async {
    if (!_isAndroid) return;

    if (!notificationsEnabled) {
      await disableRegistration(accessToken: accessToken);
      return;
    }
    if (accessToken == null || accessToken.isEmpty ||
        !Environment.hasSupabaseConfig) {
      return;
    }
    if (!await initialize()) return;

    final permissionGranted =
        await LocalNotificationService.instance.areNotificationsEnabled();
    if (!permissionGranted) return;

    _accessToken = accessToken;
    _refreshAccessToken = refreshAccessToken;
    _registrationEnabled = true;
    final token = await _messaging.getToken();
    if (token == null || token.isEmpty) return;
    await _registerToken(token);

    _tokenRefreshSubscription ??= _messaging.onTokenRefresh.listen((token) {
      if (_registrationEnabled) unawaited(_registerToken(token));
    });
  }

  Future<void> disableRegistration({String? accessToken}) async {
    _registrationEnabled = false;
    if (!_isAndroid || !await initialize()) return;

    final token = _registeredToken ?? await _messaging.getToken();
    final authorization = accessToken ?? _accessToken;
    if (token != null && token.isNotEmpty &&
        authorization != null && authorization.isNotEmpty &&
        Environment.hasSupabaseConfig) {
      try {
        await _sendRegistrationRequest(
          action: 'unregister',
          token: token,
          accessToken: authorization,
        );
        _registeredToken = null;
      } catch (error) {
        debugPrint(
          '[RemoteNotifications] Device unregistration deferred: ${error.runtimeType}',
        );
      }
    }

    _accessToken = null;
    _refreshAccessToken = null;
  }

  Future<void> _registerToken(String token) async {
    final authorization = _accessToken;
    if (authorization == null || authorization.isEmpty ||
        !Environment.hasSupabaseConfig) {
      return;
    }

    try {
      await _sendRegistrationRequest(
        action: 'register',
        token: token,
        previousToken: _registeredToken == token ? null : _registeredToken,
        accessToken: authorization,
      );
      _accessToken = authorization;
      _registeredToken = token;
    } on DioException catch (error) {
      final refresh = _refreshAccessToken;
      if (error.response?.statusCode != 401 || refresh == null) {
        debugPrint(
          '[RemoteNotifications] Device registration deferred: ${error.runtimeType}',
        );
        return;
      }
      try {
        final refreshed = await refresh();
        if (refreshed == null || refreshed.isEmpty) return;
        await _sendRegistrationRequest(
          action: 'register',
          token: token,
          previousToken: _registeredToken == token ? null : _registeredToken,
          accessToken: refreshed,
        );
        _accessToken = refreshed;
        _registeredToken = token;
      } catch (retryError) {
        debugPrint(
          '[RemoteNotifications] Device registration deferred: ${retryError.runtimeType}',
        );
      }
    } catch (error) {
      debugPrint(
        '[RemoteNotifications] Device registration deferred: ${error.runtimeType}',
      );
    }
  }

  Future<void> _sendRegistrationRequest({
    required String action,
    required String token,
    required String accessToken,
    String? previousToken,
  }) async {
    final dio = Dio(
      BaseOptions(
        baseUrl: '${Environment.supabaseUrl}/functions/v1/',
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        headers: <String, String>{
          'apikey': Environment.supabaseAnonKey,
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
    await dio.post<void>(
      'register-device-token',
      data: <String, String>{
        'action': action,
        'token': token,
        if (previousToken != null && previousToken != token)
          'previous_token': previousToken,
      },
    );
  }

  Future<void> _showForegroundMessage(RemoteMessage message) async {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'CineTrekker update';
    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        'A followed show has an update.';
    await LocalNotificationService.instance.showImmediateNotification(
      title: title,
      body: body,
      payload: _routeFor(message.data),
      notificationId: _foregroundNotificationId(message),
    );
  }

  static int _foregroundNotificationId(RemoteMessage message) {
    final identity = message.data['notification_id']?.toString() ??
        message.messageId ??
        DateTime.now().microsecondsSinceEpoch.toString();
    final id = identity.hashCode & 0x7fffffff;
    return id == 0 ? 1 : id;
  }

  void _openMessageRoute(RemoteMessage message) {
    LocalNotificationService.instance.handleExternalNotificationTap(
      _routeFor(message.data),
    );
  }

  static String _routeFor(Map<String, dynamic> data) {
    final route = data['route']?.toString();
    if (route != null &&
        (route == '/notifications' || route == '/tv-tracking' ||
            RegExp(r'^/tv/\d+$').hasMatch(route))) {
      return route;
    }
    final showId = data['show_id']?.toString();
    if (showId != null && RegExp(r'^\d+$').hasMatch(showId)) {
      return '/tv/$showId';
    }
    return '/notifications';
  }
}
