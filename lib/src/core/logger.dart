import 'dart:convert';
import 'package:talker/talker.dart';
import 'package:uuid/uuid.dart';
import 'user_trail.dart';
import 'http_overrides.dart';
import 'loading_monitor.dart';

enum LogLevel { debug, info, warn, error, fatal }
enum LogComponent { http, ui, state, nav, file, platform, lifecycle, timer, memory, app, function }

class Logger {
  static final Logger _instance = Logger._internal();
  factory Logger() => _instance;
  Logger._internal();

  late final Talker _talker;
  late final String _sessionId;
  late final DateTime _sessionStart;
  String? _correlationId;
  final _correlationStack = <String>[];
  bool _initialized = false;
  bool _enabled = true;

  /// Minimum log level - controls which logs are printed.
  /// Default: WARN (only WARN, ERROR, FATAL are logged)
  /// Use LogLevel.debug for verbose mode (all logs).
  LogLevel minLevel = LogLevel.warn;

  /// Callbacks for Flutter context (set by AutoLogger)
  List<String> Function()? getRouteStack;
  Map<String, dynamic> Function()? getStateSnapshot;

  void init({bool enabled = true, LogLevel minLevel = LogLevel.warn}) {
    if (_initialized) return;
    _sessionId = const Uuid().v4().substring(0, 8).toUpperCase();
    _sessionStart = DateTime.now();
    _talker = Talker(settings: TalkerSettings(enabled: enabled, useHistory: true, maxHistoryItems: 1000));
    _enabled = enabled;
    this.minLevel = minLevel;
    _initialized = true;
  }

  Talker get talker => _talker;
  String get sessionId => _sessionId;
  bool get isEnabled => _initialized && _enabled;
  
  String get _sessionTime {
    final elapsed = DateTime.now().difference(_sessionStart);
    final seconds = elapsed.inMilliseconds / 1000;
    return '${seconds.toStringAsFixed(1)}s';
  }

  String startCorrelation() {
    final cid = 'CID-${const Uuid().v4().substring(0, 8)}';
    _correlationStack.add(cid);
    _correlationId = cid;
    return cid;
  }

  void endCorrelation() {
    if (_correlationStack.isNotEmpty) {
      _correlationStack.removeLast();
      _correlationId = _correlationStack.isNotEmpty ? _correlationStack.last : null;
    }
  }

  String get currentCorrelationId => _correlationId ?? '-';

  Future<T> withCorrelation<T>(Future<T> Function() operation) async {
    startCorrelation();
    try { return await operation(); } finally { endCorrelation(); }
  }

  void log({required LogLevel level, required LogComponent component, required String eventType,
      required String message, Map<String, dynamic>? metadata, String? correlationId, Object? error, StackTrace? stackTrace}) {
    if (!isEnabled) return;
    // Filter by minimum log level (debug=0, info=1, warn=2, error=3, fatal=4)
    if (level.index < minLevel.index) return;

    final cid = correlationId ?? currentCorrelationId;
    final meta = metadata != null ? json.encode(metadata) : '{}';
    final formatted = '[$_sessionTime] [${level.name.toUpperCase()}] [$_sessionId] [$cid] '
        '[${component.name.toUpperCase()}] [$eventType] | $message | $meta';

    switch (level) {
      case LogLevel.debug: _talker.debug(formatted);
      case LogLevel.info: _talker.info(formatted);
      case LogLevel.warn: _talker.warning(formatted);
      case LogLevel.error: _talker.error(formatted, error, stackTrace);
      case LogLevel.fatal: _talker.critical(formatted, error, stackTrace);
    }
  }

  /// Generate fingerprint for deduplication (same error + same location = same fingerprint)
  String _fingerprint(Object? error, StackTrace? stack) {
    final errorType = error.runtimeType.toString();
    final topFrames = stack?.toString().split('\n').take(3).join('|') ?? '';
    final raw = '$errorType|$topFrames';
    var hash = 0;
    for (var i = 0; i < raw.length; i++) {
      hash = ((hash << 5) - hash) + raw.codeUnitAt(i);
      hash &= 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0').toUpperCase();
  }

  List<String> _extractFiles(StackTrace? stack) {
    if (stack == null) return [];
    final lines = stack.toString().split('\n');
    final files = <String>[];
    final filePattern = RegExp(r'\(package:([^/]+)/(.+\.dart)');
    for (final line in lines) {
      // Skip flutter SDK, dart SDK, and common packages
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
        files.add(match.group(2)!);  // Just the file path within package
      }
    }
    return files.toSet().toList();
  }

  Map<String, dynamic> _getContext() {
    return {
      if (getRouteStack != null) 'routeStack': getRouteStack!(),
      if (getStateSnapshot != null) 'state': getStateSnapshot!(),
      'pendingOps': loadingMonitor.activeOperations.toList(),
      'pendingHttp': pendingHttpRequests.keys.toList(),
    };
  }

  /// Extract the caller's source location from stack trace
  /// Returns file:line where the logging function was called
  String? _getSourceLocation() {
    final stack = StackTrace.current.toString().split('\n');
    // Skip frames: _getSourceLocation, problem/crash/timeout/stuck, and find caller
    for (int i = 2; i < stack.length && i < 10; i++) {
      final line = stack[i];
      // Skip internal frames
      if (line.contains('package:auto_logger/') ||
          line.contains('package:dart_auto_logger/') ||
          line.contains('package:flutter/') ||
          line.contains('dart:')) {
        continue;
      }

      // Extract file:line from stack frame
      // Format: #N      function (package:app/path/file.dart:123:45)
      final match = RegExp(r'\((.+\.dart):(\d+)').firstMatch(line);
      if (match != null) {
        final file = match.group(1)!;
        final lineNum = match.group(2)!;
        // Extract just filename from path
        final fileName = file.split('/').last;
        return '$fileName:$lineNum';
      }
    }
    return null;
  }

  /// Get trigger action from user trail - what user did before the problem
  Map<String, dynamic>? _getTriggerAction() {
    final trail = userTrail.getRecentActions(1);
    return trail.isNotEmpty ? trail.last : null;
  }

  void problem(LogComponent component, String eventType, String message,
      {Map<String, dynamic>? metadata, Object? error, StackTrace? stackTrace}) {
    final fp = error != null ? _fingerprint(error, stackTrace) : null;
    final files = _extractFiles(stackTrace);
    final trailData = userTrail.getRecentWithHash(20);
    final context = _getContext();
    final sourceLocation = _getSourceLocation();
    final triggerAction = _getTriggerAction();
    log(level: LogLevel.error, component: component, eventType: eventType,
        message: '⚠️PROBLEM $message', metadata: {
          if (sourceLocation != null) 'sourceLocation': sourceLocation,
          if (triggerAction != null) 'triggerAction': triggerAction,
          if (fp != null) 'fingerprint': fp,
          if (files.isNotEmpty) 'files': files,
          'stack': stackTrace?.toString(),
          'userTrail': trailData.trail,
          'trailHash': trailData.hash,
          ...context,
          ...?metadata
        }, error: error, stackTrace: stackTrace);
  }

  void crash(LogComponent component, String message, Object error, StackTrace? stackTrace,
      {Map<String, dynamic>? metadata}) {
    final fp = _fingerprint(error, stackTrace);
    final files = _extractFiles(stackTrace);
    final trailData = userTrail.getRecentWithHash(20);
    final context = _getContext();
    final sourceLocation = _getSourceLocation();
    final triggerAction = _getTriggerAction();
    log(level: LogLevel.fatal, component: component, eventType: 'CRASH',
        message: '🔴CRASH $message', metadata: {
          if (sourceLocation != null) 'sourceLocation': sourceLocation,
          if (triggerAction != null) 'triggerAction': triggerAction,
          'fingerprint': fp,
          if (files.isNotEmpty) 'files': files,
          'stack': stackTrace?.toString(),
          'userTrail': trailData.trail,
          'trailHash': trailData.hash,
          ...context,
          ...?metadata
        }, error: error, stackTrace: stackTrace);
  }

  void timeout(LogComponent component, String operation, Duration duration,
      {Duration? threshold, Map<String, dynamic>? metadata}) {
    final trailData = userTrail.getRecentWithHash(20);
    final context = _getContext();
    final sourceLocation = _getSourceLocation();
    final triggerAction = _getTriggerAction();
    log(level: LogLevel.error, component: component, eventType: 'TIMEOUT',
        message: '⏰TIMEOUT $operation exceeded ${duration.inMilliseconds}ms',
        metadata: {
          if (sourceLocation != null) 'sourceLocation': sourceLocation,
          if (triggerAction != null) 'triggerAction': triggerAction,
          'operation': operation,
          'durationMs': duration.inMilliseconds,
          if (threshold != null) 'thresholdMs': threshold.inMilliseconds,
          'userTrail': trailData.trail,
          'trailHash': trailData.hash,
          ...context,
          ...?metadata
        });
  }

  void stuck(LogComponent component, String operation, Duration duration, {Map<String, dynamic>? metadata}) {
    final trailData = userTrail.getRecentWithHash(20);
    final context = _getContext();
    final sourceLocation = _getSourceLocation();
    final triggerAction = _getTriggerAction();
    log(level: LogLevel.warn, component: component, eventType: 'STUCK_OPERATION',
        message: '❌STUCK $operation running for ${duration.inMilliseconds}ms',
        metadata: {
          if (sourceLocation != null) 'sourceLocation': sourceLocation,
          if (triggerAction != null) 'triggerAction': triggerAction,
          'operation': operation,
          'durationMs': duration.inMilliseconds,
          'userTrail': trailData.trail,
          'trailHash': trailData.hash,
          ...context,
          ...?metadata
        });
  }
}

/// Global logger instance
final logger = Logger();
