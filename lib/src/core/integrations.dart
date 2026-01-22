/// Optional integrations for common packages.
///
/// These require additional dependencies in your pubspec.yaml.
/// Only use integrations for packages your project actually uses.
library;

import 'dart:async';
import '../core/logger.dart';
import '../core/user_trail.dart';
import '../core/loading_monitor.dart';
import '../core/http_overrides.dart';

// WebSocket: Use LoggingWebSocketChannel for cross-platform support (native + web)
// See websocket_channel.dart - exported from main library

// ============================================================================
// DIO INTERCEPTOR (REQUIRED FOR WEB - HttpOverrides don't work on web!)
// Usage: dio.interceptors.add(LoggingDioInterceptor());
// ============================================================================

/// Dio logging interceptor - REQUIRED for HTTP logging on Flutter Web
/// HttpOverrides only work with dart:io which is NOT available on web.
///
/// Usage:
/// ```dart
/// final dio = Dio();
/// dio.interceptors.add(LoggingDioInterceptor());
/// ```
class LoggingDioInterceptor {
  final Map<int, DateTime> _requestTimes = {};
  final Map<int, String> _correlationIds = {};

  /// Call this in onRequest
  void onRequest(dynamic options) {
    final cid = logger.startCorrelation();
    _requestTimes[options.hashCode] = DateTime.now();
    _correlationIds[options.hashCode] = cid;
    logger.log(
      level: LogLevel.debug,
      component: LogComponent.http,
      eventType: 'HTTP_START',
      message: '${options.method} ${options.uri}',
      metadata: {
        'method': options.method,
        'url': options.uri.toString(),
        'headers': options.headers?.toString(),
      },
      correlationId: cid,
    );
  }

  /// Call this in onResponse
  void onResponse(dynamic response) {
    final start = _requestTimes.remove(response.requestOptions.hashCode);
    final cid = _correlationIds.remove(response.requestOptions.hashCode);
    final ms = start != null ? DateTime.now().difference(start).inMilliseconds : 0;
    logger.log(
      level: response.statusCode >= 400 ? LogLevel.error : LogLevel.debug,
      component: LogComponent.http,
      eventType: 'HTTP_COMPLETE',
      message: '${response.requestOptions.method} ${response.requestOptions.uri} ${response.statusCode} ${ms}ms',
      metadata: {
        'method': response.requestOptions.method,
        'url': response.requestOptions.uri.toString(),
        'status': response.statusCode,
        'ms': ms,
      },
      correlationId: cid,
    );
    if (cid != null) logger.endCorrelation();
  }

  /// Call this in onError
  void onError(dynamic error) {
    final start = _requestTimes.remove(error.requestOptions.hashCode);
    final cid = _correlationIds.remove(error.requestOptions.hashCode);
    final ms = start != null ? DateTime.now().difference(start).inMilliseconds : 0;
    logger.problem(
      LogComponent.http,
      'HTTP_ERROR',
      '${error.requestOptions.method} ${error.requestOptions.uri} failed (${ms}ms)',
      error: error.error ?? error.message,
      stackTrace: error.stackTrace,
      metadata: {
        'method': error.requestOptions.method,
        'url': error.requestOptions.uri.toString(),
        'status': error.response?.statusCode,
        'ms': ms,
      },
    );
    if (cid != null) logger.endCorrelation();
  }
}

/// Global Dio interceptor instance
final loggingDioInterceptor = LoggingDioInterceptor();

// ============================================================================
// BLOC INTEGRATION
// Create your own observer extending BlocObserver:
// ```dart
// class LoggingBlocObserver extends BlocObserver {
//   @override
//   void onCreate(BlocBase bloc) {
//     super.onCreate(bloc);
//     blocLogging.onCreate(bloc);
//   }
//   @override
//   void onEvent(Bloc bloc, Object? event) {
//     super.onEvent(bloc, event);
//     blocLogging.onEvent(bloc, event);
//   }
//   @override
//   void onChange(BlocBase bloc, Change change) {
//     super.onChange(bloc, change);
//     blocLogging.onChange(bloc, change);
//   }
//   @override
//   void onTransition(Bloc bloc, Transition transition) {
//     super.onTransition(bloc, transition);
//     blocLogging.onTransition(bloc, transition);
//   }
//   @override
//   void onError(BlocBase bloc, Object error, StackTrace stackTrace) {
//     super.onError(bloc, error, stackTrace);
//     blocLogging.onError(bloc, error, stackTrace);
//   }
//   @override
//   void onClose(BlocBase bloc) {
//     super.onClose(bloc);
//     blocLogging.onClose(bloc);
//   }
// }
// ```
// Usage: Bloc.observer = LoggingBlocObserver();
// ============================================================================

/// BLoC logging helper - call these from your BlocObserver subclass
class BlocLogging {
  void onCreate(dynamic bloc) {
    logger.log(level: LogLevel.debug, component: LogComponent.state, eventType: 'BLOC_CREATE',
        message: 'BLoC created: ${bloc.runtimeType}', metadata: {'bloc': bloc.runtimeType.toString()});
  }

  void onEvent(dynamic bloc, Object? event) {
    logger.log(level: LogLevel.debug, component: LogComponent.state, eventType: 'BLOC_EVENT',
        message: 'Event: ${event.runtimeType} → ${bloc.runtimeType}',
        metadata: {'bloc': bloc.runtimeType.toString(), 'event': event.runtimeType.toString()});
  }

  void onChange(dynamic bloc, dynamic change) {
    logger.log(level: LogLevel.debug, component: LogComponent.state, eventType: 'BLOC_CHANGE',
        message: 'Change: ${bloc.runtimeType}',
        metadata: {'bloc': bloc.runtimeType.toString(), 'current': change.currentState.runtimeType.toString(), 'next': change.nextState.runtimeType.toString()});
  }

  void onTransition(dynamic bloc, dynamic transition) {
    logger.log(level: LogLevel.debug, component: LogComponent.state, eventType: 'BLOC_TRANSITION',
        message: 'Transition: ${bloc.runtimeType}',
        metadata: {'bloc': bloc.runtimeType.toString(), 'event': transition.event.runtimeType.toString(),
                   'current': transition.currentState.runtimeType.toString(), 'next': transition.nextState.runtimeType.toString()});
  }

  void onError(dynamic bloc, Object error, StackTrace stackTrace) {
    logger.problem(LogComponent.state, 'BLOC_ERROR', 'BLoC error: ${bloc.runtimeType}',
        error: error, stackTrace: stackTrace, metadata: {'bloc': bloc.runtimeType.toString()});
  }

  void onClose(dynamic bloc) {
    logger.log(level: LogLevel.debug, component: LogComponent.state, eventType: 'BLOC_CLOSE',
        message: 'BLoC closed: ${bloc.runtimeType}', metadata: {'bloc': bloc.runtimeType.toString()});
  }
}

final blocLogging = BlocLogging();

// ============================================================================
// RIVERPOD INTEGRATION
// Requires: flutter_riverpod package
//
// Create your own observer extending ProviderObserver:
// ```dart
// class LoggingProviderObserver extends ProviderObserver {
//   @override
//   void didAddProvider(ProviderBase provider, Object? value, ProviderContainer container) {
//     riverpodLogging.didAddProvider(provider, value, container);
//   }
//   @override
//   void didUpdateProvider(ProviderBase provider, Object? previousValue, Object? newValue, ProviderContainer container) {
//     riverpodLogging.didUpdateProvider(provider, previousValue, newValue, container);
//   }
//   @override
//   void didDisposeProvider(ProviderBase provider, ProviderContainer container) {
//     riverpodLogging.didDisposeProvider(provider, container);
//   }
//   @override
//   void providerDidFail(ProviderBase provider, Object error, StackTrace stackTrace, ProviderContainer container) {
//     riverpodLogging.providerDidFail(provider, error, stackTrace, container);
//   }
// }
// ```
// Usage: ProviderScope(observers: [LoggingProviderObserver()], child: ...)
// ============================================================================

/// Riverpod logging helper - call these from your ProviderObserver subclass
class RiverpodLogging {
  void didAddProvider(dynamic provider, Object? value, dynamic container) {
    logger.log(level: LogLevel.debug, component: LogComponent.state, eventType: 'PROVIDER_ADD',
        message: 'Provider added: ${provider.runtimeType}', metadata: {'provider': provider.runtimeType.toString()});
  }

  void didUpdateProvider(dynamic provider, Object? previousValue, Object? newValue, dynamic container) {
    logger.log(level: LogLevel.debug, component: LogComponent.state, eventType: 'PROVIDER_UPDATE',
        message: 'Provider updated: ${provider.runtimeType}', metadata: {'provider': provider.runtimeType.toString()});
  }

  void didDisposeProvider(dynamic provider, dynamic container) {
    logger.log(level: LogLevel.debug, component: LogComponent.state, eventType: 'PROVIDER_DISPOSE',
        message: 'Provider disposed: ${provider.runtimeType}', metadata: {'provider': provider.runtimeType.toString()});
  }

  void providerDidFail(dynamic provider, Object error, StackTrace stackTrace, dynamic container) {
    logger.problem(LogComponent.state, 'PROVIDER_FAIL', 'Provider failed: ${provider.runtimeType}',
        error: error, stackTrace: stackTrace, metadata: {'provider': provider.runtimeType.toString()});
  }
}

final riverpodLogging = RiverpodLogging();

// ============================================================================
// GETX INTEGRATION
// Usage: Get.config(enableLog: true); then use GetX normally
// ============================================================================
// GetX uses print() which is captured by zone logging automatically

// ============================================================================
// APPWRITE REALTIME INTEGRATION
// Usage: appwriteLogger.subscribe(realtime.subscribe(['executions']));
// ============================================================================
class AppwriteLogger {
  StreamSubscription? _subscription;

  void subscribe(Stream<dynamic> realtimeStream) {
    _subscription?.cancel();
    _subscription = realtimeStream.listen(
      (event) {
        final payload = event.payload as Map<String, dynamic>?;
        if (payload != null) {
          final stdout = payload['stdout'] as String?;
          final stderr = payload['stderr'] as String?;
          final status = payload['status'] as String?;
          final functionId = payload['functionId'] as String?;

          if (stdout != null && stdout.isNotEmpty) {
            logger.log(level: LogLevel.info, component: LogComponent.function, eventType: 'FUNCTION_STDOUT',
                message: 'Function output', metadata: {'functionId': functionId, 'stdout': stdout, 'status': status});
          }
          if (stderr != null && stderr.isNotEmpty) {
            final trailData = userTrail.getRecentWithHash(20);
            logger.log(level: LogLevel.error, component: LogComponent.function, eventType: 'FUNCTION_STDERR',
                message: '⚠️PROBLEM Function error output', metadata: {
                  'functionId': functionId,
                  'stderr': stderr,
                  'status': status,
                  'userTrail': trailData.trail,
                  'trailHash': trailData.hash,
                  'pendingOps': loadingMonitor.activeOperations.toList(),
                  'pendingHttp': pendingHttpRequests.keys.toList(),
                  if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
                  if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
                });
          }
        }
      },
      onError: (e, st) {
        logger.problem(LogComponent.function, 'REALTIME_ERROR', 'Appwrite realtime error', error: e, stackTrace: st);
      },
    );
  }

  void unsubscribe() {
    _subscription?.cancel();
    _subscription = null;
  }
}

final appwriteLogger = AppwriteLogger();

// ============================================================================
// DRIFT SQL - Use loggingQueryInterceptor from drift_interceptor.dart
// Usage: NativeDatabase.createInBackground(file).interceptWith(loggingQueryInterceptor)
// See drift_interceptor.dart for the implementation
// ============================================================================

// ============================================================================
// WEBSOCKET - Use LoggingWebSocketChannel (cross-platform)
// See websocket_channel.dart for the implementation
// Usage: final channel = LoggingWebSocketChannel.connect(Uri.parse('wss://...'));
// ============================================================================

// ============================================================================
// GRPC LOGGING HELPER
// gRPC uses HTTP/2 which bypasses HttpOverrides, so manual logging is needed
// Usage: final result = await grpcLogger.call('Service.Method', () => stub.method(request));
// ============================================================================

/// gRPC logging helper - internal class used by GrpcLogger
/// Note: This is NOT a gRPC ClientInterceptor - use grpcLogger.call() wrapper instead
class GrpcLoggingHelper {
  /// Call this at the start of a gRPC method
  String onRequest(String method, dynamic request) {
    final cid = logger.startCorrelation();
    logger.log(
      level: LogLevel.debug,
      component: LogComponent.http,
      eventType: 'GRPC_START',
      message: 'gRPC call: $method',
      metadata: {
        'method': method,
        'request': request?.toString().substring(0, (request?.toString().length ?? 0).clamp(0, 500)),
      },
      correlationId: cid,
    );
    return cid;
  }

  /// Call this when gRPC returns successfully
  void onResponse(String cid, String method, dynamic response, int durationMs) {
    logger.log(
      level: durationMs > 1000 ? LogLevel.warn : LogLevel.debug,
      component: LogComponent.http,
      eventType: 'GRPC_COMPLETE',
      message: 'gRPC done: $method (${durationMs}ms)',
      metadata: {
        'method': method,
        'ms': durationMs,
        'response': response?.toString().substring(0, (response?.toString().length ?? 0).clamp(0, 500)),
      },
      correlationId: cid,
    );
    logger.endCorrelation();
  }

  /// Call this when gRPC fails
  void onError(String cid, String method, Object error, StackTrace? stackTrace) {
    logger.problem(
      LogComponent.http,
      'GRPC_ERROR',
      'gRPC failed: $method',
      error: error,
      stackTrace: stackTrace,
      metadata: {'method': method},
    );
    logger.endCorrelation();
  }
}

/// Convenience wrapper for gRPC calls with automatic logging
/// Usage: final result = await grpcLogger.call('MyService.GetUser', () => stub.getUser(request));
class GrpcLogger {
  final _helper = GrpcLoggingHelper();

  Future<T> call<T>(String method, Future<T> Function() grpcCall) async {
    final start = DateTime.now();
    final cid = _helper.onRequest(method, null);
    try {
      final result = await grpcCall();
      final ms = DateTime.now().difference(start).inMilliseconds;
      _helper.onResponse(cid, method, result, ms);
      return result;
    } catch (e, st) {
      _helper.onError(cid, method, e, st);
      rethrow;
    }
  }
}

final grpcLogger = GrpcLogger();

// ============================================================================
// SHARED PREFERENCES LOGGING WRAPPER
// Works on all platforms including web (where dart:io file logging doesn't work)
// Usage:
// ```dart
// final prefs = await SharedPreferences.getInstance();
// final loggingPrefs = LoggingSharedPreferences(prefs);
// await loggingPrefs.setString('key', 'value');
// ```
// ============================================================================

/// Logging wrapper for SharedPreferences - logs all read/write operations
/// Essential for web where dart:io file logging doesn't work
class LoggingSharedPreferences {
  final dynamic _prefs;  // SharedPreferences instance

  LoggingSharedPreferences(this._prefs);

  // Write operations
  Future<bool> setString(String key, String value) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_SET_STRING',
        message: 'Prefs set: $key (${value.length} chars)', metadata: {'key': key, 'length': value.length});
    return await _prefs.setString(key, value);
  }

  Future<bool> setInt(String key, int value) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_SET_INT',
        message: 'Prefs set: $key = $value', metadata: {'key': key, 'value': value});
    return await _prefs.setInt(key, value);
  }

  Future<bool> setDouble(String key, double value) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_SET_DOUBLE',
        message: 'Prefs set: $key = $value', metadata: {'key': key, 'value': value});
    return await _prefs.setDouble(key, value);
  }

  Future<bool> setBool(String key, bool value) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_SET_BOOL',
        message: 'Prefs set: $key = $value', metadata: {'key': key, 'value': value});
    return await _prefs.setBool(key, value);
  }

  Future<bool> setStringList(String key, List<String> value) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_SET_LIST',
        message: 'Prefs set: $key (${value.length} items)', metadata: {'key': key, 'count': value.length});
    return await _prefs.setStringList(key, value);
  }

  // Read operations
  String? getString(String key) {
    final value = _prefs.getString(key);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_GET_STRING',
        message: 'Prefs get: $key (${value?.length ?? 0} chars)', metadata: {'key': key, 'found': value != null});
    return value;
  }

  int? getInt(String key) {
    final value = _prefs.getInt(key);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_GET_INT',
        message: 'Prefs get: $key = $value', metadata: {'key': key, 'value': value});
    return value;
  }

  double? getDouble(String key) {
    final value = _prefs.getDouble(key);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_GET_DOUBLE',
        message: 'Prefs get: $key = $value', metadata: {'key': key, 'value': value});
    return value;
  }

  bool? getBool(String key) {
    final value = _prefs.getBool(key);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_GET_BOOL',
        message: 'Prefs get: $key = $value', metadata: {'key': key, 'value': value});
    return value;
  }

  List<String>? getStringList(String key) {
    final value = _prefs.getStringList(key);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_GET_LIST',
        message: 'Prefs get: $key (${value?.length ?? 0} items)', metadata: {'key': key, 'count': value?.length});
    return value;
  }

  // Delete operations
  Future<bool> remove(String key) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_REMOVE',
        message: 'Prefs remove: $key', metadata: {'key': key});
    return await _prefs.remove(key);
  }

  Future<bool> clear() async {
    logger.log(level: LogLevel.warn, component: LogComponent.file, eventType: 'PREFS_CLEAR',
        message: 'Prefs clear all', metadata: {});
    return await _prefs.clear();
  }

  bool containsKey(String key) {
    final exists = _prefs.containsKey(key);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_CONTAINS',
        message: 'Prefs contains: $key = $exists', metadata: {'key': key, 'exists': exists});
    return exists;
  }

  Set<String> getKeys() {
    final keys = _prefs.getKeys() as Set<String>;
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'PREFS_KEYS',
        message: 'Prefs keys (${keys.length})', metadata: {'count': keys.length});
    return keys;
  }
}

// ============================================================================
// HIVE LOGGING WRAPPER
// For apps using Hive as storage (works on all platforms including web)
// Usage:
// ```dart
// final box = await Hive.openBox('myBox');
// final loggingBox = LoggingHiveBox(box);
// await loggingBox.put('key', 'value');
// ```
// ============================================================================

/// Logging wrapper for Hive Box - logs all read/write operations
class LoggingHiveBox<T> {
  final dynamic _box;  // Box<T> instance
  final String _boxName;

  LoggingHiveBox(this._box, {String? name}) : _boxName = name ?? 'unknown';

  Future<void> put(dynamic key, T value) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'HIVE_PUT',
        message: 'Hive put: $_boxName[$key]', metadata: {'box': _boxName, 'key': key.toString()});
    await _box.put(key, value);
  }

  T? get(dynamic key, {T? defaultValue}) {
    final value = _box.get(key, defaultValue: defaultValue);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'HIVE_GET',
        message: 'Hive get: $_boxName[$key]', metadata: {'box': _boxName, 'key': key.toString(), 'found': value != null});
    return value;
  }

  Future<void> delete(dynamic key) async {
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'HIVE_DELETE',
        message: 'Hive delete: $_boxName[$key]', metadata: {'box': _boxName, 'key': key.toString()});
    await _box.delete(key);
  }

  Future<int> clear() async {
    logger.log(level: LogLevel.warn, component: LogComponent.file, eventType: 'HIVE_CLEAR',
        message: 'Hive clear: $_boxName', metadata: {'box': _boxName});
    return await _box.clear();
  }

  bool containsKey(dynamic key) {
    final exists = _box.containsKey(key);
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'HIVE_CONTAINS',
        message: 'Hive contains: $_boxName[$key] = $exists', metadata: {'box': _boxName, 'key': key.toString(), 'exists': exists});
    return exists;
  }

  Iterable<dynamic> get keys {
    final k = _box.keys;
    logger.log(level: LogLevel.debug, component: LogComponent.file, eventType: 'HIVE_KEYS',
        message: 'Hive keys: $_boxName (${k.length})', metadata: {'box': _boxName, 'count': k.length});
    return k;
  }

  int get length => _box.length;
  bool get isEmpty => _box.isEmpty;
  bool get isNotEmpty => _box.isNotEmpty;
}
