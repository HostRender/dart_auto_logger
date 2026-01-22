import 'dart:async';
import 'dart:convert';
import 'exceptions.dart';
import 'logger.dart';
import 'http_overrides.dart';
import 'loading_monitor.dart';
import 'user_trail.dart';
import 'config.dart';

/// Global default timeout for withTimeout() calls
/// Defaults to global config (30 seconds) but can be overridden here
/// Individual calls can also override with the timeout parameter
Duration get defaultTimeout => _defaultTimeout ?? autoLoggerConfig.defaultTimeout;
set defaultTimeout(Duration value) => _defaultTimeout = value;
Duration? _defaultTimeout;

Future<T> safeApiCall<T>(String operation, Future<T> Function() call) async {
  final cid = logger.startCorrelation();
  logger.log(level: LogLevel.debug, component: LogComponent.http, eventType: 'API_START',
      message: 'API: $operation', metadata: {'op': operation}, correlationId: cid);
  try {
    final r = await call();
    logger.log(level: LogLevel.debug, component: LogComponent.http, eventType: 'API_COMPLETE',
        message: 'API done: $operation', metadata: {'op': operation}, correlationId: cid);
    return r;
  } catch (e, st) {
    logger.problem(LogComponent.http, 'API_FAILED', '$operation failed', error: e, stackTrace: st);
    throw NetworkException('$operation failed', originalError: e, originalStackTrace: st, context: {'op': operation});
  } finally {
    logger.endCorrelation();
  }
}

T parseJson<T>(String operation, String jsonString, T Function(Map<String, dynamic>) parser) {
  try {
    return parser(json.decode(jsonString) as Map<String, dynamic>);
  } catch (e, st) {
    logger.problem(LogComponent.app, 'PARSE_FAILED', '$operation parse failed', error: e, stackTrace: st);
    throw ParseException('Failed to parse $operation', input: jsonString.substring(0, jsonString.length.clamp(0, 100)), originalError: e, originalStackTrace: st);
  }
}

void validateResponse(String operation, Map<String, dynamic> response, List<String> required) {
  for (final f in required) {
    if (!response.containsKey(f)) {
      logger.problem(LogComponent.http, 'VALIDATION_FAILED', 'Missing: $f in $operation', metadata: {'field': f, 'op': operation});
      throw ValidationException('Missing field: $f', field: f, context: {'op': operation, 'keys': response.keys.toList()});
    }
  }
}

List<String> _extractFiles(String stack) {
  final lines = stack.split('\n');
  final files = <String>[];
  final filePattern = RegExp(r'\(package:([^/]+)/(.+\.dart)');
  for (final line in lines) {
    if (line.contains('package:flutter/') ||
        line.contains('package:dart/') ||
        line.contains('dart:') ||
        line.contains('package:talker/') ||
        line.contains('package:dart_auto_logger/') ||
        line.contains('package:auto_logger/')) {
      continue;
    }
    final match = filePattern.firstMatch(line);
    if (match != null) {
      files.add(match.group(2)!);
    }
  }
  return files.toSet().toList();
}

Future<T> withTimeout<T>(String operation, Future<T> Function() call, {Duration? timeout}) async {
  final effectiveTimeout = timeout ?? defaultTimeout;
  final fullStack = StackTrace.current.toString();
  try {
    return await call().timeout(effectiveTimeout);
  } on TimeoutException {
    final trailData = userTrail.getRecentWithHash(20);
    logger.timeout(LogComponent.app, operation, effectiveTimeout, metadata: {
      'files': _extractFiles(fullStack),
      'stack': fullStack,
      'pendingOps': loadingMonitor.activeOperations.toList(),
      'pendingHttp': pendingHttpRequests.keys.toList(),
      'userTrail': trailData.trail,
      'trailHash': trailData.hash,
      if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
      if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
    });
    throw AppTimeoutException(operation, effectiveTimeout);
  }
}
