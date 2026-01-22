import 'package:meta/meta.dart';

@immutable
abstract class AppException implements Exception {
  final String message;
  final String? code;
  final Map<String, dynamic>? context;
  final Object? originalError;
  final StackTrace? originalStackTrace;

  const AppException(this.message, {this.code, this.context, this.originalError, this.originalStackTrace});

  @override
  String toString() => '$runtimeType: $message${code != null ? ' [$code]' : ''}${context != null ? ' $context' : ''}';
}

@immutable
class NetworkException extends AppException {
  final int? statusCode;
  final String? url;
  const NetworkException(super.message, {this.statusCode, this.url, super.code, super.context, super.originalError, super.originalStackTrace});
}

@immutable
class ValidationException extends AppException {
  final String? field;
  final dynamic invalidValue;
  const ValidationException(super.message, {this.field, this.invalidValue, super.code, super.context});
}

@immutable
class NotFoundException extends AppException {
  final String? resourceType;
  final String? resourceId;
  const NotFoundException(super.message, {this.resourceType, this.resourceId, super.code, super.context});
}

@immutable
class StateException extends AppException {
  final String? expectedState;
  final String? actualState;
  const StateException(super.message, {this.expectedState, this.actualState, super.code, super.context});
}

@immutable
class AppTimeoutException extends AppException {
  final String operation;
  final Duration timeout;
  AppTimeoutException(this.operation, this.timeout, {super.context})
      : super('$operation timed out after ${timeout.inMilliseconds}ms');
}

@immutable
class PermissionException extends AppException {
  final String? permission;
  const PermissionException(super.message, {this.permission, super.code, super.context});
}

@immutable
class AuthenticationException extends AppException {
  const AuthenticationException(super.message, {super.code, super.context});
}

@immutable
class StorageException extends AppException {
  final String? path;
  const StorageException(super.message, {this.path, super.code, super.context, super.originalError, super.originalStackTrace});
}

@immutable
class ParseException extends AppException {
  final String? input;
  final String? expectedFormat;
  const ParseException(super.message, {this.input, this.expectedFormat, super.code, super.context, super.originalError, super.originalStackTrace});
}
