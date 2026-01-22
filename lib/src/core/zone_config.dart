import 'dart:async';
import 'logger.dart';
import 'config.dart';
import 'user_trail.dart';
import 'loading_monitor.dart';
import 'http_overrides.dart';

// Recursion guard for print logging
bool _inPrintHandler = false;

ZoneSpecification get loggingZoneSpec => ZoneSpecification(
  print: (self, parent, zone, line) {
    // Prevent infinite recursion: logger.log() -> Talker.print() -> this handler
    if (_inPrintHandler) {
      parent.print(zone, line);
      return;
    }
    _inPrintHandler = true;
    try {
      final timestamp = DateTime.now().toUtc().toIso8601String();
      // Log the print statement (this will call Talker which calls print, but guard prevents recursion)
      logger.log(level: LogLevel.debug, component: LogComponent.app, eventType: 'PRINT',
          message: line, metadata: {'timestamp': timestamp});
      parent.print(zone, '[$timestamp] $line');
    } finally {
      _inPrintHandler = false;
    }
  },
  handleUncaughtError: (self, parent, zone, error, stackTrace) {
    logger.crash(LogComponent.app, 'Uncaught zone error', error, stackTrace);
    parent.handleUncaughtError(zone, error, stackTrace);
  },
  createTimer: (self, parent, zone, duration, callback) {
    logger.log(level: LogLevel.debug, component: LogComponent.timer, eventType: 'TIMER_CREATE',
        message: 'Timer ${duration.inMilliseconds}ms', metadata: {'ms': duration.inMilliseconds});
    return parent.createTimer(zone, duration, () {
      logger.log(level: LogLevel.debug, component: LogComponent.timer, eventType: 'TIMER_FIRE',
          message: 'Timer fired ${duration.inMilliseconds}ms', metadata: {'ms': duration.inMilliseconds});
      callback();
    });
  },
  createPeriodicTimer: (self, parent, zone, duration, callback) {
    logger.log(level: LogLevel.debug, component: LogComponent.timer, eventType: 'PERIODIC_CREATE',
        message: 'Periodic timer ${duration.inMilliseconds}ms', metadata: {'ms': duration.inMilliseconds});
    var count = 0;
    return parent.createPeriodicTimer(zone, duration, (timer) {
      count++;
      logger.log(level: LogLevel.debug, component: LogComponent.timer, eventType: 'PERIODIC_FIRE',
          message: 'Periodic #$count', metadata: {'count': count, 'ms': duration.inMilliseconds});
      callback(timer);
    });
  },
  scheduleMicrotask: (self, parent, zone, callback) {
    parent.scheduleMicrotask(zone, callback);
  },
  registerCallback: <R>(self, parent, zone, R Function() callback) {
    return parent.registerCallback(zone, () {
      final start = DateTime.now();
      try {
        return callback();
      } finally {
        final ms = DateTime.now().difference(start).inMilliseconds;
        if (ms > autoLoggerConfig.slowCallbackThresholdMs) {
          final trailData = userTrail.getRecentWithHash(20);
          final triggerAction = trailData.trail.isNotEmpty ? trailData.trail.last : null;
          logger.log(level: LogLevel.warn, component: LogComponent.app, eventType: 'SLOW_CALLBACK',
              message: '⚠️PROBLEM Callback took ${ms}ms', metadata: {
                'ms': ms,
                if (triggerAction != null) 'triggerAction': triggerAction,
                'userTrail': trailData.trail,
                'trailHash': trailData.hash,
                'pendingOps': loadingMonitor.activeOperations.toList(),
                'pendingHttp': pendingHttpRequests.keys.toList(),
                if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
                if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
              });
        }
      }
    });
  },
  registerUnaryCallback: <R, T>(self, parent, zone, R Function(T) callback) {
    return parent.registerUnaryCallback(zone, (T arg) {
      final start = DateTime.now();
      try {
        return callback(arg);
      } finally {
        final ms = DateTime.now().difference(start).inMilliseconds;
        if (ms > autoLoggerConfig.slowCallbackThresholdMs) {
          final trailData = userTrail.getRecentWithHash(20);
          final triggerAction = trailData.trail.isNotEmpty ? trailData.trail.last : null;
          logger.log(level: LogLevel.warn, component: LogComponent.app, eventType: 'SLOW_CALLBACK',
              message: '⚠️PROBLEM Unary callback took ${ms}ms', metadata: {
                'ms': ms,
                if (triggerAction != null) 'triggerAction': triggerAction,
                'userTrail': trailData.trail,
                'trailHash': trailData.hash,
                'pendingOps': loadingMonitor.activeOperations.toList(),
                'pendingHttp': pendingHttpRequests.keys.toList(),
                if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
                if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
              });
        }
      }
    });
  },
  registerBinaryCallback: <R, T1, T2>(self, parent, zone, R Function(T1, T2) callback) {
    return parent.registerBinaryCallback(zone, (T1 a, T2 b) {
      final start = DateTime.now();
      try {
        return callback(a, b);
      } finally {
        final ms = DateTime.now().difference(start).inMilliseconds;
        if (ms > autoLoggerConfig.slowCallbackThresholdMs) {
          final trailData = userTrail.getRecentWithHash(20);
          final triggerAction = trailData.trail.isNotEmpty ? trailData.trail.last : null;
          logger.log(level: LogLevel.warn, component: LogComponent.app, eventType: 'SLOW_CALLBACK',
              message: '⚠️PROBLEM Binary callback took ${ms}ms', metadata: {
                'ms': ms,
                if (triggerAction != null) 'triggerAction': triggerAction,
                'userTrail': trailData.trail,
                'trailHash': trailData.hash,
                'pendingOps': loadingMonitor.activeOperations.toList(),
                'pendingHttp': pendingHttpRequests.keys.toList(),
                if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
                if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
              });
        }
      }
    });
  },
  fork: (self, parent, zone, specification, zoneValues) {
    // Merge child spec with logging spec if a child spec is provided
    // This ensures logging continues in forked zones
    final childSpec = specification;
    // ignore: recursive_getters
    final mergedSpec = childSpec == null ? loggingZoneSpec : _mergeSpecs(childSpec, loggingZoneSpec);
    return parent.fork(zone, mergedSpec, zoneValues);
  },
);

/// Merge two zone specifications, with the first taking priority for handlers
/// but logging still occurring via the second spec's wrappers.
ZoneSpecification _mergeSpecs(ZoneSpecification primary, ZoneSpecification logging) {
  return ZoneSpecification(
    handleUncaughtError: (self, parent, zone, error, stackTrace) {
      // Log first, then delegate to primary handler if it exists
      logger.crash(LogComponent.app, 'Uncaught zone error (forked)', error, stackTrace);
      if (primary.handleUncaughtError != null) {
        primary.handleUncaughtError!(self, parent, zone, error, stackTrace);
      } else {
        parent.handleUncaughtError(zone, error, stackTrace);
      }
    },
    print: primary.print ?? logging.print,
    createTimer: primary.createTimer ?? logging.createTimer,
    createPeriodicTimer: primary.createPeriodicTimer ?? logging.createPeriodicTimer,
    scheduleMicrotask: primary.scheduleMicrotask ?? logging.scheduleMicrotask,
    registerCallback: primary.registerCallback ?? logging.registerCallback,
    registerUnaryCallback: primary.registerUnaryCallback ?? logging.registerUnaryCallback,
    registerBinaryCallback: primary.registerBinaryCallback ?? logging.registerBinaryCallback,
    fork: primary.fork ?? logging.fork,
    errorCallback: primary.errorCallback,
    run: primary.run,
    runUnary: primary.runUnary,
    runBinary: primary.runBinary,
  );
}

/// Run code with zone-based logging. For synchronous code.
/// Returns null if an error occurred and was caught.
R? runWithLogging<R>(R Function() body, {void Function(Object, StackTrace)? onError}) {
  return runZonedGuarded(body, (error, stack) {
    logger.crash(LogComponent.app, 'Uncaught error', error, stack);
    onError?.call(error, stack);
  }, zoneSpecification: loggingZoneSpec);
}

/// Run async code with zone-based logging.
/// Throws if the body throws (after logging).
Future<R> runWithLoggingAsync<R>(Future<R> Function() body, {void Function(Object, StackTrace)? onError}) async {
  R? result;
  Object? caughtError;

  await runZonedGuarded(() async {
    result = await body();
  }, (error, stack) {
    logger.crash(LogComponent.app, 'Uncaught async error', error, stack);
    caughtError = error;
    onError?.call(error, stack);
  }, zoneSpecification: loggingZoneSpec);

  if (caughtError != null) {
    throw caughtError!;
  }
  return result as R;
}
