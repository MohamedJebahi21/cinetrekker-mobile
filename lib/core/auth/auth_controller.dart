import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../constants/environment.dart';
import 'auth_session.dart';

final authControllerProvider =
    AsyncNotifierProvider<AuthController, CineTrekkerAuthSession?>(
      AuthController.new,
    );

class AuthRequestFailure extends StateError {
  AuthRequestFailure({required String message, this.statusCode, this.errorCode})
    : super(message);

  final int? statusCode;
  final String? errorCode;
}

class AuthController extends AsyncNotifier<CineTrekkerAuthSession?> {
  static const _storage = FlutterSecureStorage();
  static const _pkceVerifierKey = 'cinetrekker_oauth_code_verifier';
  static const _recoveryVerifierKey = 'cinetrekker_recovery_code_verifier';
  static const _recoveryStateKey = 'cinetrekker_recovery_flow_state';

  @visibleForTesting
  static Map<String, String> parseCallbackValues(Uri uri) => <String, String>{
    if (uri.fragment.isNotEmpty) ...Uri.splitQueryString(uri.fragment),
    ...uri.queryParameters,
  };

  @visibleForTesting
  static String? parsePasswordRecoveryCode(
    Uri uri, {
    required String expectedState,
  }) {
    if (uri.scheme != 'cinetrekker' ||
        uri.host != 'auth' ||
        uri.path != '/reset') {
      return null;
    }
    final values = parseCallbackValues(uri);
    if (expectedState.isEmpty || values['state'] != expectedState) return null;
    final code = values['code'];
    return code == null || code.isEmpty ? null : code;
  }

  Dio? _dioInstance;
  Future<CineTrekkerAuthSession?>? _refreshInFlight;
  String? _refreshTokenInFlight;

  Dio get _dio {
    return _dioInstance ??= Dio(
      BaseOptions(
        baseUrl: '${Environment.supabaseUrl}/auth/v1',
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        headers: <String, String>{
          'apikey': Environment.supabaseAnonKey,
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
  }

  @override
  Future<CineTrekkerAuthSession?> build() async {
    if (!Environment.hasSupabaseConfig) return null;
    final stored = await _storage.read(key: AppConstants.authSessionStorageKey);
    if (stored == null || stored.isEmpty) return null;

    late final CineTrekkerAuthSession session;
    try {
      final decoded = jsonDecode(stored);
      if (decoded is! Map) {
        throw const FormatException('Stored session is not an object.');
      }
      session = CineTrekkerAuthSession.fromJson(
        decoded.cast<String, dynamic>(),
      );
    } catch (_) {
      await _storage.delete(key: AppConstants.authSessionStorageKey);
      return null;
    }

    if (!session.isExpired) return session;
    if (session.refreshToken.isEmpty) {
      await _storage.delete(key: AppConstants.authSessionStorageKey);
      return null;
    }

    try {
      return await _refresh(session.refreshToken);
    } catch (error) {
      if (shouldClearStoredSessionAfterRefreshFailure(error)) {
        await _storage.delete(key: AppConstants.authSessionStorageKey);
        return null;
      }
      if (kDebugMode) {
        debugPrint('[Auth] Startup refresh deferred: ${error.runtimeType}');
      }
      // Keep the refresh token so the session can recover when connectivity
      // returns. API requests will perform the normal one-time 401 refresh.
      return session;
    }
  }

  @visibleForTesting
  static bool shouldClearStoredSessionAfterRefreshFailure(Object error) =>
      error is AuthRequestFailure &&
      (error.statusCode == 400 || error.statusCode == 401) &&
      _isConfirmedInvalidRefreshToken(error);

  static bool _isConfirmedInvalidRefreshToken(AuthRequestFailure error) {
    const terminalCodes = <String>{
      'invalid_grant',
      'refresh_token_not_found',
      'refresh_token_already_used',
      'refresh_token_revoked',
    };
    final code = error.errorCode?.toLowerCase();
    if (code != null && terminalCodes.contains(code)) return true;

    final message = error.message.toLowerCase();
    return message.contains('invalid refresh token') ||
        message.contains('refresh token not found') ||
        message.contains('refresh token already used') ||
        message.contains('refresh token revoked');
  }

  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    await _run(() async {
      final payload = await _post(
        '/token?grant_type=password',
        <String, dynamic>{'email': email.trim(), 'password': password},
      );
      final session = CineTrekkerAuthSession.fromApiJson(payload);
      await _persist(session);
      return session;
    });
  }

  Future<void> signUpWithPassword({
    required String email,
    required String password,
    Map<String, dynamic> metadata = const <String, dynamic>{},
  }) async {
    await _run(() async {
      final payload = await _post('/signup', <String, dynamic>{
        'email': email.trim(),
        'password': password,
        if (metadata.isNotEmpty) 'data': metadata,
      });
      final accessToken = payload['access_token'];
      final user = payload['user'];
      if (accessToken is String && accessToken.isNotEmpty && user is Map) {
        final session = CineTrekkerAuthSession.fromApiJson(payload);
        await _persist(session);
        return session;
      }
      return null;
    });
  }

  Future<void> sendPasswordReset({
    required String email,
    String? redirectTo,
  }) async {
    await _run(() async {
      final verifier = _generateCodeVerifier();
      final flowState = _generateCodeVerifier();
      final redirect = Uri.parse(
        redirectTo == null || redirectTo.isEmpty
            ? 'cinetrekker://auth/reset'
            : redirectTo,
      );
      if (redirect.scheme != 'cinetrekker' ||
          redirect.host != 'auth' ||
          redirect.path != '/reset') {
        throw StateError(
          'Password recovery requires the CineTrekker callback.',
        );
      }
      final callback = redirect.replace(
        queryParameters: <String, String>{
          ...redirect.queryParameters,
          'state': flowState,
        },
      );
      await _storage.write(key: _recoveryVerifierKey, value: verifier);
      await _storage.write(key: _recoveryStateKey, value: flowState);
      try {
        await _post(
          '/recover',
          <String, dynamic>{
            'email': email.trim(),
            'code_challenge': _codeChallenge(verifier),
            'code_challenge_method': 's256',
          },
          queryParameters: <String, String>{'redirect_to': callback.toString()},
        );
        return null;
      } catch (_) {
        await _storage.delete(key: _recoveryVerifierKey);
        await _storage.delete(key: _recoveryStateKey);
        rethrow;
      }
    }, preserveSession: true);
  }

  Future<void> signInWithGoogle() async {
    final verifier = _generateCodeVerifier();
    final challenge = _codeChallenge(verifier);
    await _storage.write(key: _pkceVerifierKey, value: verifier);

    final uri = Uri.parse('${Environment.supabaseUrl}/auth/v1/authorize')
        .replace(
          queryParameters: <String, String>{
            'provider': 'google',
            'redirect_to': 'cinetrekker://auth/callback',
            'code_challenge': challenge,
            'code_challenge_method': 'S256',
          },
        );
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      throw StateError('Could not open the Google sign-in page.');
    }
  }

  Future<void> completeOAuthCallback(Uri uri) async {
    if (uri.scheme != 'cinetrekker' ||
        uri.host != 'auth' ||
        uri.path != '/callback') {
      throw StateError('This Google sign-in callback is invalid.');
    }
    await _run(() async {
      final values = parseCallbackValues(uri);

      final code = values['code'];
      if (code == null || code.isEmpty) {
        throw StateError(
          'Google sign-in did not return an authorization code.',
        );
      }
      final verifier = await _storage.read(key: _pkceVerifierKey);
      if (verifier == null || verifier.isEmpty) {
        throw StateError('Missing PKCE verifier for Google sign-in.');
      }
      try {
        final payload = await _post('/token?grant_type=pkce', <String, dynamic>{
          'auth_code': code,
          'code_verifier': verifier,
        });
        await _storage.delete(key: _pkceVerifierKey);
        final session = CineTrekkerAuthSession.fromApiJson(payload);
        await _persist(session);
        return session;
      } finally {
        await _storage.delete(key: _pkceVerifierKey);
      }
    }, preserveSession: true);
  }

  Future<void> completePasswordRecovery(Uri uri) async {
    final verifier = await _storage.read(key: _recoveryVerifierKey);
    final expectedState = await _storage.read(key: _recoveryStateKey);
    if (verifier == null || verifier.isEmpty || expectedState == null) {
      throw StateError(
        'No password recovery request is waiting for this link.',
      );
    }
    final code = parsePasswordRecoveryCode(uri, expectedState: expectedState);
    if (code == null) {
      throw StateError(
        'This password reset link is invalid, does not match this request, or has expired.',
      );
    }

    try {
      await _run(() async {
        final payload = await _post('/token?grant_type=pkce', <String, dynamic>{
          'auth_code': code,
          'code_verifier': verifier,
        });
        final session = CineTrekkerAuthSession.fromApiJson(payload);
        await _persist(session);
        return session;
      }, preserveSession: true);
    } finally {
      await _storage.delete(key: _recoveryVerifierKey);
      await _storage.delete(key: _recoveryStateKey);
    }
  }

  Future<void> updatePassword(String password) async {
    final session = state.valueOrNull;
    if (session == null || session.accessToken.isEmpty) {
      throw StateError('Open a valid password reset link to continue.');
    }

    await _run(() async {
      await _dio.put<Map<String, dynamic>>(
        '/user',
        data: <String, dynamic>{'password': password},
        options: Options(
          headers: <String, String>{
            'Authorization': 'Bearer ${session.accessToken}',
          },
        ),
      );
      await _persist(session);
      return session;
    }, preserveSession: true);
  }

  Future<void> signOut() async {
    final current = state.valueOrNull;
    try {
      if (current != null && current.accessToken.isNotEmpty) {
        await _dio.post<void>(
          '/logout',
          options: Options(
            headers: <String, String>{
              'Authorization': 'Bearer ${current.accessToken}',
            },
          ),
        );
      }
    } finally {
      await _storage.delete(key: AppConstants.authSessionStorageKey);
      await _storage.delete(key: _pkceVerifierKey);
      await _storage.delete(key: _recoveryVerifierKey);
      await _storage.delete(key: _recoveryStateKey);
      state = const AsyncData<CineTrekkerAuthSession?>(null);
    }
  }

  /// Refreshes the current session using the stored refresh token.
  /// Returns the new session, or null if refresh is not possible.
  Future<CineTrekkerAuthSession?> refreshSession() async {
    final current = state.valueOrNull;
    final refreshToken = current?.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      return null;
    }
    try {
      final session = await _refresh(refreshToken);
      state = AsyncData<CineTrekkerAuthSession?>(session);
      return session;
    } catch (error) {
      if (kDebugMode) {
        debugPrint('[Auth] Session refresh failed: ${error.runtimeType}');
      }
      if (shouldClearStoredSessionAfterRefreshFailure(error)) {
        await _storage.delete(key: AppConstants.authSessionStorageKey);
        state = const AsyncData<CineTrekkerAuthSession?>(null);
      } else {
        // Keep the current session available when refresh failed because of a
        // transient network/server error. The caller can retry after recovery.
        state = AsyncData<CineTrekkerAuthSession?>(current);
      }
      return null;
    }
  }

  Future<CineTrekkerAuthSession?> _refresh(String refreshToken) async {
    final current = _refreshInFlight;
    if (current != null && _refreshTokenInFlight == refreshToken) {
      return current;
    }

    late final Future<CineTrekkerAuthSession?> refreshFuture;
    refreshFuture = _performRefresh(refreshToken).whenComplete(() {
      if (identical(_refreshInFlight, refreshFuture)) {
        _refreshInFlight = null;
        _refreshTokenInFlight = null;
      }
    });
    _refreshTokenInFlight = refreshToken;
    _refreshInFlight = refreshFuture;
    return refreshFuture;
  }

  Future<CineTrekkerAuthSession?> _performRefresh(String refreshToken) async {
    final payload = await _post(
      '/token?grant_type=refresh_token',
      <String, dynamic>{'refresh_token': refreshToken},
    );
    final session = CineTrekkerAuthSession.fromApiJson(payload);
    await _persist(session);
    return session;
  }

  Future<void> _run(
    Future<CineTrekkerAuthSession?> Function() operation, {
    bool preserveSession = false,
  }) async {
    final previous = state.valueOrNull;
    state = const AsyncLoading<CineTrekkerAuthSession?>();
    try {
      final result = await operation();
      state = AsyncData<CineTrekkerAuthSession?>(
        result ?? (preserveSession ? previous : null),
      );
    } catch (error, stackTrace) {
      state = AsyncError<CineTrekkerAuthSession?>(error, stackTrace);
      if (preserveSession && previous != null) {
        state = AsyncData<CineTrekkerAuthSession?>(previous);
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    Map<String, String>? queryParameters,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        path,
        data: body,
        queryParameters: queryParameters,
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty authentication response.');
      }
      return data;
    } on DioException catch (error) {
      final data = error.response?.data;
      Object? message;
      Object? errorCode;
      if (data is Map) {
        message =
            data['msg'] ??
            data['message'] ??
            data['error_description'] ??
            data['error'];
        errorCode = data['error_code'] ?? data['error'];
      }
      throw AuthRequestFailure(
        statusCode: error.response?.statusCode,
        errorCode: errorCode?.toString(),
        message:
            message?.toString() ??
            error.message ??
            'Authentication request failed.',
      );
    }
  }

  Future<void> _persist(CineTrekkerAuthSession session) async {
    await _storage.write(
      key: AppConstants.authSessionStorageKey,
      value: jsonEncode(session.toStorageJson()),
    );
  }

  static String _generateCodeVerifier() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String _codeChallenge(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }
}
