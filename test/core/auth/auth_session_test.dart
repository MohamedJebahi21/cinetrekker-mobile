import 'package:flutter_test/flutter_test.dart';
import 'package:cinetrekker_android/core/auth/auth_controller.dart';
import 'package:cinetrekker_android/core/auth/auth_session.dart';

void main() {
  test(
    'password recovery accepts only a state-matched PKCE authorization code',
    () {
      final uri = Uri.parse(
        'cinetrekker://auth/reset?state=expected&code=one-time-code&type=recovery',
      );

      expect(
        AuthController.parsePasswordRecoveryCode(
          uri,
          expectedState: 'expected',
        ),
        'one-time-code',
      );
      expect(
        AuthController.parsePasswordRecoveryCode(
          uri,
          expectedState: 'different',
        ),
        isNull,
      );
    },
  );

  test('password recovery rejects implicit tokens and non-app callbacks', () {
    final implicitTokens = Uri.parse(
      'cinetrekker://auth/reset?state=expected#access_token=access&refresh_token=refresh',
    );
    final wrongCallback = Uri.parse(
      'https://cinetrekker.vercel.app/auth/reset?state=expected&code=code',
    );

    expect(
      AuthController.parsePasswordRecoveryCode(
        implicitTokens,
        expectedState: 'expected',
      ),
      isNull,
    );
    expect(
      AuthController.parsePasswordRecoveryCode(
        wrongCallback,
        expectedState: 'expected',
      ),
      isNull,
    );
  });

  test('parses a Supabase password session', () {
    final session = CineTrekkerAuthSession.fromJson(<String, dynamic>{
      'access_token': 'access',
      'refresh_token': 'refresh',
      'expires_in': 3600,
      'expires_at': (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3600,
      'user': <String, dynamic>{
        'id': 'user-1',
        'email': 'user@example.com',
        'user_metadata': <String, dynamic>{'full_name': 'Test User'},
      },
    });
    expect(session.user.id, 'user-1');
    expect(session.user.displayName, 'Test User');
    expect(session.isExpired, isFalse);
  });

  test('redacts access tokens in toString', () {
    final session = CineTrekkerAuthSession.fromJson(<String, dynamic>{
      'access_token': 'secret-access',
      'refresh_token': 'secret-refresh',
      'expires_in': 3600,
      'user': <String, dynamic>{'id': 'user-1'},
    });
    expect(session.toString(), isNot(contains('secret-access')));
    expect(session.toString(), contains('user-1'));
  });

  test('only clears a saved session for terminal refresh responses', () {
    expect(
      AuthController.shouldClearStoredSessionAfterRefreshFailure(
        AuthRequestFailure(
          statusCode: 400,
          errorCode: 'refresh_token_not_found',
          message: 'Invalid Refresh Token: Refresh Token Not Found',
        ),
      ),
      isTrue,
    );
    expect(
      AuthController.shouldClearStoredSessionAfterRefreshFailure(
        AuthRequestFailure(
          statusCode: 401,
          message: 'Invalid Refresh Token: Refresh Token Already Used',
        ),
      ),
      isTrue,
    );
    expect(
      AuthController.shouldClearStoredSessionAfterRefreshFailure(
        AuthRequestFailure(statusCode: 400, message: 'Malformed request.'),
      ),
      isFalse,
    );
    expect(
      AuthController.shouldClearStoredSessionAfterRefreshFailure(
        AuthRequestFailure(statusCode: 503, message: 'Service unavailable.'),
      ),
      isFalse,
    );
    expect(
      AuthController.shouldClearStoredSessionAfterRefreshFailure(
        AuthRequestFailure(message: 'Connection timed out.'),
      ),
      isFalse,
    );
  });
}
