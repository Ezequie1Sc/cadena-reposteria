import 'package:equatable/equatable.dart';

enum AppErrorType {
  network,
  timeout,
  serviceUnavailable,
  routingUnavailable,
  unauthorized,
  forbidden,
  validation,
  notFound,
  conflict,
  quoteExpired,
  rateLimited,
  server,
  ambiguousCommercial,
  unknown,
}

class AppException extends Equatable implements Exception {
  const AppException({
    required this.type,
    required this.message,
    this.statusCode,
    this.code,
    this.retryAfterSeconds,
    this.fieldErrors = const {},
  });

  final AppErrorType type;
  final String message;
  final int? statusCode;
  final String? code;
  final int? retryAfterSeconds;
  final Map<String, String> fieldErrors;

  bool get isRetryable =>
      type == AppErrorType.network ||
      type == AppErrorType.timeout ||
      type == AppErrorType.serviceUnavailable;

  @override
  List<Object?> get props =>
      [type, message, statusCode, code, retryAfterSeconds, fieldErrors];

  @override
  String toString() =>
      'AppException($type, status=$statusCode, message=$message)';
}
