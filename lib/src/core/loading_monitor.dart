import 'dart:async';
import 'logger.dart';
import 'http_overrides.dart';
import 'user_trail.dart';
import 'config.dart';

class _OpInfo {
  final DateTime started;
  final Duration threshold;
  final String callStack;
  _OpInfo(this.started, this.threshold, this.callStack);
}

class LoadingMonitor {
  static final LoadingMonitor _instance = LoadingMonitor._internal();
  factory LoadingMonitor() => _instance;
  LoadingMonitor._internal();

  final _activeOperations = <String, _OpInfo>{};
  Timer? _checkTimer;

  /// Stuck operation threshold (default from global config: 10s)
  /// Individual track() calls can override with the threshold parameter
  Duration get stuckThreshold => _stuckThreshold ?? autoLoggerConfig.stuckOperationThreshold;
  set stuckThreshold(Duration value) => _stuckThreshold = value;
  Duration? _stuckThreshold;

  /// Start monitoring for stuck operations
  /// checkInterval defaults to global config (2s) but can be overridden
  void startMonitoring({Duration? checkInterval}) {
    final interval = checkInterval ?? autoLoggerConfig.loadingCheckInterval;
    _checkTimer?.cancel();
    _checkTimer = Timer.periodic(interval, (_) => _checkStuck());
  }

  void stopMonitoring() {
    _checkTimer?.cancel();
    _checkTimer = null;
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

  void _checkStuck() {
    final now = DateTime.now();
    for (final entry in _activeOperations.entries) {
      final duration = now.difference(entry.value.started);
      if (duration > entry.value.threshold) {
        final trailData = userTrail.getRecentWithHash(20);
        logger.stuck(LogComponent.app, entry.key, duration, metadata: {
          'files': _extractFiles(entry.value.callStack),
          'stack': entry.value.callStack,
          'pendingOps': _activeOperations.keys.toList(),
          'pendingHttp': pendingHttpRequests.keys.toList(),
          'userTrail': trailData.trail,
          'trailHash': trailData.hash,
          if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
          if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
        });
      }
    }
  }

  Future<T> track<T>(String operation, Future<T> Function() work, {Duration? threshold}) async {
    final effectiveThreshold = threshold ?? stuckThreshold;
    final fullStack = StackTrace.current.toString();
    _activeOperations[operation] = _OpInfo(DateTime.now(), effectiveThreshold, fullStack);
    logger.log(level: LogLevel.debug, component: LogComponent.app, eventType: 'LOADING_START',
        message: 'Started: $operation', metadata: {'op': operation, 'threshold_ms': effectiveThreshold.inMilliseconds});
    try {
      final result = await work();
      logger.log(level: LogLevel.debug, component: LogComponent.app, eventType: 'LOADING_COMPLETE',
          message: 'Completed: $operation', metadata: {'op': operation, 'ms': DateTime.now().difference(_activeOperations[operation]!.started).inMilliseconds});
      return result;
    } catch (e, st) {
      logger.problem(LogComponent.app, 'LOADING_FAILED', '$operation failed', error: e, stackTrace: st);
      rethrow;
    } finally {
      _activeOperations.remove(operation);
    }
  }

  Set<String> get activeOperations => _activeOperations.keys.toSet();
}

final loadingMonitor = LoadingMonitor();
