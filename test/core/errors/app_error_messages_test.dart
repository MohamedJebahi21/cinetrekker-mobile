import 'package:cinetrekker_android/core/errors/app_error_messages.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final requestOptions = RequestOptions(path: '/titles');

  group('describeAppError', () {
    test('uses a recoverable message for connection failures', () {
      final error = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.connectionError,
      );

      expect(
        describeAppError(error),
        'We couldn’t reach CineTrekker. Check your connection and try again.',
      );
      expect(appErrorMessageKey(error), 'error_connection');
    });

    test('does not expose credentials for authentication failures', () {
      final error = DioException(
        requestOptions: requestOptions,
        response: Response<void>(
          requestOptions: requestOptions,
          statusCode: 401,
        ),
        type: DioExceptionType.badResponse,
      );

      expect(
        describeAppError(error),
        'Your session needs attention. Please sign in again.',
      );
      expect(appErrorMessageKey(error), 'error_auth');
    });

    test('does not expose raw state or format exceptions', () {
      expect(
        describeAppError(StateError('internal connection string')),
        'We couldn’t load that right now. Please try again.',
      );
      expect(
        describeAppError(const FormatException('raw parser detail')),
        'We received an unexpected response. Please try again.',
      );
      expect(
        appErrorMessageKey(const FormatException('raw parser detail')),
        'error_unexpected_response',
      );
    });

    test('maps service and generic failures to translation keys', () {
      final serviceError = DioException(
        requestOptions: requestOptions,
        response: Response<void>(
          requestOptions: requestOptions,
          statusCode: 503,
        ),
        type: DioExceptionType.badResponse,
      );

      expect(appErrorMessageKey(serviceError), 'error_service');
      expect(appErrorMessageKey(StateError('private detail')), 'error_load');
      expect(appErrorMessageKey(Exception('private detail')), 'error_generic');
    });
  });
}
