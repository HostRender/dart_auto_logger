# AI Guide - dart_auto_logger

## Dependencies
```yaml
dependencies:
  dart_auto_logger: ^1.0.0
```

## Appwrite Functions (automatic: HTTP, files, errors, timers)
```dart
import 'package:dart_auto_logger/dart_auto_logger.dart';

Future<dynamic> main(final context) async {
  return DartAutoLogger.runDart(() async {
    return context.res.json({'ok': true});
  });
}
```

## Configuration
```dart
// ============================================================================
// GLOBAL CONFIG (affects all operations - set once at start)
// ============================================================================

// Log level (default: WARN - only WARN/ERROR/FATAL logged)
logger.minLevel = LogLevel.debug;  // Enable verbose logging

// Slow callback threshold (default: 2000ms)
autoLoggerConfig.slowCallbackThresholdMs = 1000;  // Override to 1 second

// Default timeout for withTimeout() (default: 2min)
autoLoggerConfig.defaultTimeoutMs = 60000;  // Override to 1 minute

// Stuck operation threshold (default: 2min)
autoLoggerConfig.stuckOperationThresholdMs = 60000;  // Override to 1 minute

// Loading check interval (default: 5s)
autoLoggerConfig.loadingCheckIntervalMs = 2000;  // Override to 2 seconds

// User trail max items (default: 100) - max user actions to track
autoLoggerConfig.userTrailMaxItems = 50;  // Decrease for simple Appwrite functions

// ============================================================================
// INDIVIDUAL OVERRIDES (override global for specific calls)
// ============================================================================

// Override stuck threshold for one operation
await loadingMonitor.track('op', () => call(), threshold: Duration(seconds: 60));

// Override timeout for one call
await withTimeout('op', () => call(), timeout: Duration(seconds: 120));
```

## HTTP Logging

```dart
// NATIVE: automatic via HttpOverrides (no setup needed)

// If using Dio: add interceptor for logging
final dio = Dio();
dio.interceptors.add(InterceptorsWrapper(
  onRequest: (o, h) { loggingDioInterceptor.onRequest(o); h.next(o); },
  onResponse: (r, h) { loggingDioInterceptor.onResponse(r); h.next(r); },
  onError: (e, h) { loggingDioInterceptor.onError(e); h.next(e); },
));
```

## Optional Integrations

```dart
// BLoC
class LoggingBlocObserver extends BlocObserver {
  @override void onCreate(BlocBase b) { super.onCreate(b); blocLogging.onCreate(b); }
  @override void onEvent(Bloc b, Object? e) { super.onEvent(b, e); blocLogging.onEvent(b, e); }
  @override void onChange(BlocBase b, Change c) { super.onChange(b, c); blocLogging.onChange(b, c); }
  @override void onTransition(Bloc b, Transition t) { super.onTransition(b, t); blocLogging.onTransition(b, t); }
  @override void onError(BlocBase b, Object e, StackTrace s) { super.onError(b, e, s); blocLogging.onError(b, e, s); }
  @override void onClose(BlocBase b) { super.onClose(b); blocLogging.onClose(b); }
}
Bloc.observer = LoggingBlocObserver();

// Riverpod
class LoggingProviderObserver extends ProviderObserver {
  @override void didAddProvider(ProviderBase p, Object? v, ProviderContainer c) => riverpodLogging.didAddProvider(p, v, c);
  @override void didUpdateProvider(ProviderBase p, Object? prev, Object? next, ProviderContainer c) => riverpodLogging.didUpdateProvider(p, prev, next, c);
  @override void didDisposeProvider(ProviderBase p, ProviderContainer c) => riverpodLogging.didDisposeProvider(p, c);
  @override void providerDidFail(ProviderBase p, Object e, StackTrace s, ProviderContainer c) => riverpodLogging.providerDidFail(p, e, s, c);
}
ProviderScope(observers: [LoggingProviderObserver()], child: ...)

// Appwrite Realtime (see function logs in IDE)
appwriteLogger.subscribe(realtime.subscribe(['executions']));

// Drift SQL (add .interceptWith to your database setup - logs ALL queries automatically)
NativeDatabase.createInBackground(file).interceptWith(loggingQueryInterceptor)

// WebSocket (cross-platform)
final channel = LoggingWebSocketChannel.connect(Uri.parse('wss://example.com/ws'));
channel.stream.listen((msg) => print(msg));
channel.sink.add('Hello');

// gRPC (HTTP/2 bypasses HttpOverrides)
final result = await grpcLogger.call('Service.Method', () => stub.method(request));

// SharedPreferences
final loggingPrefs = LoggingSharedPreferences(await SharedPreferences.getInstance());

// Hive
final loggingBox = LoggingHiveBox(await Hive.openBox('myBox'), name: 'myBox');
```

## Manual Logging
```dart
logger.log(level: LogLevel.info, component: LogComponent.app, eventType: 'EVENT', message: 'msg', metadata: {});
logger.problem(LogComponent.http, 'API_ERROR', 'Failed');
logger.crash(LogComponent.app, 'Fatal', error, stackTrace);
logger.timeout(LogComponent.http, 'op', Duration(seconds: 10));
logger.stuck(LogComponent.ui, 'op', Duration(seconds: 5));
await logger.withCorrelation(() async { /* grouped logs */ });
```

## Exceptions (9 types)
```dart
throw NetworkException('msg', statusCode: 500, url: url);
throw ValidationException('msg', field: 'email', invalidValue: v);
throw NotFoundException('msg', resourceType: 'User', resourceId: id);
throw StateException('msg', expectedState: 'ready', actualState: 'loading');
throw AppTimeoutException('op', Duration(seconds: 10));
throw PermissionException('msg', permission: 'camera');
throw AuthenticationException('msg');
throw StorageException('msg', path: '/file');
throw ParseException('msg', input: json);
```

## Validation (9 utilities)
```dart
Validate.notNull(v, 'name');       Validate.notEmpty(s, 'name');
Validate.listNotEmpty(l, 'name');  Validate.positive(n, 'name');
Validate.nonNegative(n, 'name');   Validate.inRange(n, 'name', 0, 100);
Validate.percentage(n, 'name');    Validate.email(s, 'name');
Validate.isTrue(cond, 'msg', field: 'name');
```

## Safe Utilities
```dart
final r = await safeApiCall('op', () => api.call());
final d = parseJson('op', jsonStr, Model.fromJson);
validateResponse('op', json, ['id', 'email']);
```

## Log Format
```
[45.2s] [LEVEL] [SESSION] [CID] [COMPONENT] [EVENT] | MESSAGE | {METADATA}
```

**Markers:** `⚠️PROBLEM` `🔴CRASH` `⏰TIMEOUT` `❌STUCK`

**Dedup:** `fingerprint` (error+location), `trailHash` (user flow)

## Full Context in ALL Problem Types

Every problem marker includes complete debugging context:

```json
{
  "sourceLocation": "api_service.dart:42",
  "triggerAction": {"action": "TAP", "widget": "SubmitButton", "timestamp": "..."},
  "userTrail": ["action1", "action2", "action3"],
  "trailHash": "ABC12345",
  "pendingOps": ["fetchData", "processResult"],
  "pendingHttp": ["GET /api/data", "POST /api/result"],
  "routeStack": [...],
  "state": {...},
  "files": ["services/api.dart"],
  "fingerprint": "DEF67890"
}
```

**Key debugging fields:**
- `sourceLocation` - file:line where the problem was logged
- `triggerAction` - last user action that triggered the problem

This applies to: SLOW_CALLBACK, FUNCTION_STDERR, and all crash/timeout/stuck/problem events.

## For Flutter Apps

Use the `auto_logger` package instead for full Flutter support (navigation, lifecycle, pointer events, keyboard, frame drops, memory leaks, UI freeze detection, etc.).
