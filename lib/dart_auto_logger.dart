/// Auto Logger - Core
///
/// Pure Dart automatic logging that works in Flutter apps AND Appwrite functions.
///
/// ## Appwrite Functions
/// ```dart
/// import 'package:dart_auto_logger/dart_auto_logger.dart';
///
/// Future<dynamic> main(final context) async {
///   DartAutoLogger.initDart();  // One line!
///
///   context.log('Function started');
///   // All HTTP, errors, timers automatically logged
///
///   return context.res.json({'ok': true});
/// }
/// ```
///
/// ## Flutter Apps
/// Use `import 'package:auto_logger/auto_logger.dart'` instead for full Flutter support.
library dart_auto_logger;

import 'dart:io';
import 'src/core/logger.dart';
import 'src/core/http_overrides.dart';
import 'src/core/io_overrides.dart';
import 'src/core/zone_config.dart';

export 'src/core/config.dart';
export 'src/core/logger.dart';
export 'src/core/exceptions.dart';
export 'src/core/validation.dart';
export 'src/core/safe_api.dart';
export 'src/core/http_overrides.dart';
export 'src/core/io_overrides.dart';
export 'src/core/zone_config.dart';
export 'src/core/user_trail.dart';
export 'src/core/loading_monitor.dart';
export 'src/core/integrations.dart';
export 'src/core/websocket_channel.dart';
export 'src/core/drift_interceptor.dart';

/// Main entry point for auto logging (Dart).
class DartAutoLogger {
  DartAutoLogger._();

  static bool _initialized = false;

  /// Initialize for pure Dart (Appwrite functions, CLI apps).
  /// Sets up HTTP logging, IO logging, and zone error handling.
  ///
  /// ```dart
  /// Future<dynamic> main(final context) async {
  ///   DartAutoLogger.initDart();
  ///   // Your function code...
  /// }
  /// ```
  static void initDart({bool enabled = true}) {
    if (_initialized) return;
    logger.init(enabled: enabled);
    // Preserve any existing HTTP and IO overrides
    final existingHttpOverrides = HttpOverrides.current;
    final existingIOOverrides = IOOverrides.current;
    HttpOverrides.global = LoggingHttpOverrides(existingHttpOverrides);
    IOOverrides.global = LoggingIOOverrides(existingIOOverrides);
    _initialized = true;
    logger.log(level: LogLevel.info, component: LogComponent.function, eventType: 'INIT',
        message: 'Auto logging initialized (Dart)', metadata: {'session': logger.sessionId});
  }

  /// Run code with full zone-based logging (recommended for Appwrite functions).
  /// Catches all errors and logs timers automatically.
  ///
  /// ```dart
  /// Future<dynamic> main(final context) async {
  ///   return DartAutoLogger.runDart(() async {
  ///     // Your function code - all errors caught and logged
  ///     return context.res.json({'ok': true});
  ///   });
  /// }
  /// ```
  static Future<T> runDart<T>(Future<T> Function() body) async {
    initDart();
    return runWithLoggingAsync(body);
  }

  /// Access the logger directly for manual logging.
  static Logger get log => logger;
}
