import 'package:dio/dio.dart';

String describeAppError(Object error) => switch (appErrorMessageKey(error)) {
  'error_connection' =>
    'We couldn’t reach CineTrekker. Check your connection and try again.',
  'error_auth' => 'Your session needs attention. Please sign in again.',
  'error_service' =>
    'CineTrekker is temporarily unavailable. Please try again shortly.',
  'error_request_interrupted' =>
    'That request was interrupted. Please try again.',
  'error_secure_connection' =>
    'We couldn’t establish a secure connection. Please try again.',
  'error_load_data' => 'Unable to load data right now.',
  'error_unexpected_response' =>
    'We received an unexpected response. Please try again.',
  'error_load' => 'We couldn’t load that right now. Please try again.',
  _ => 'Something went wrong while loading data.',
};

String appErrorMessageKey(Object error) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return 'error_connection';
      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode;
        if (statusCode == 401 || statusCode == 403) {
          return 'error_auth';
        }
        if (statusCode != null) {
          return 'error_service';
        }
        return 'error_load';
      case DioExceptionType.cancel:
        return 'error_request_interrupted';
      case DioExceptionType.badCertificate:
        return 'error_secure_connection';
      case DioExceptionType.unknown:
      case DioExceptionType.transformTimeout:
        return 'error_load_data';
    }
  }

  if (error is StateError) {
    return 'error_load';
  }

  if (error is FormatException) {
    return 'error_unexpected_response';
  }

  return 'error_generic';
}
