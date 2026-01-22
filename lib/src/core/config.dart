/// Global configuration for auto_logger thresholds.
/// All thresholds can be configured globally here, and some can be overridden
/// individually per-call.
///
/// Example:
/// ```dart
/// // Configure globally (affects all future operations)
/// autoLoggerConfig.slowCallbackThresholdMs = 200;
/// autoLoggerConfig.stuckOperationThresholdMs = 30000;
///
/// // Override individually (only affects this call)
/// await loadingMonitor.track('op', () => call(), threshold: Duration(seconds: 60));
/// await withTimeout('op', () => call(), timeout: Duration(seconds: 120));
/// ```
class AutoLoggerConfig {
  static final AutoLoggerConfig _instance = AutoLoggerConfig._internal();
  factory AutoLoggerConfig() => _instance;
  AutoLoggerConfig._internal();

  // ============================================================================
  // ZONE/CALLBACK THRESHOLDS (Dart + Flutter)
  // ============================================================================

  /// Slow callback threshold in milliseconds (default: 2000ms)
  /// Reasoning: JIT pauses + debug overhead in development
  int slowCallbackThresholdMs = 2000;

  // ============================================================================
  // LOADING/TIMEOUT THRESHOLDS (Dart + Flutter)
  // ============================================================================

  /// Default timeout for withTimeout() calls in milliseconds (default: 120000ms = 2min)
  /// Reasoning: Slow network + debug overhead
  int defaultTimeoutMs = 120000;

  /// Stuck operation threshold in milliseconds (default: 120000ms = 2min)
  /// Reasoning: Same as timeout - slow network + debug overhead
  int stuckOperationThresholdMs = 120000;

  /// Loading monitor check interval in milliseconds (default: 5000ms = 5s)
  /// Reasoning: Just check frequency, not critical
  int loadingCheckIntervalMs = 5000;

  // ============================================================================
  // USER TRAIL SETTINGS
  // ============================================================================

  /// Maximum number of user actions to keep in trail history (default: 100)
  /// Industry standard: Sentry uses 100 as default
  /// Increase for complex apps with long user flows (200-500)
  /// Decrease for memory-constrained apps or simple Appwrite functions (20-50)
  int userTrailMaxItems = 100;

  // ============================================================================
  // FLUTTER-ONLY THRESHOLDS (set via performanceMonitor in Flutter apps)
  // These are here for documentation - actual values are in PerformanceMonitor
  // ============================================================================

  /// Freeze detection threshold in milliseconds (default: 5000ms)
  /// Reasoning: True freeze detection, not slow frames
  /// Configure via: performanceMonitor.freezeThresholdMs
  // int freezeThresholdMs = 5000;

  /// Activity timeout in milliseconds (default: 1000ms)
  /// Reasoning: User activity detection window
  /// Configure via: performanceMonitor.activityTimeoutMs
  // int activityTimeoutMs = 1000;

  /// Frame drop threshold in milliseconds (default: 700ms)
  /// Reasoning: Shader 300ms + debug overhead
  /// Configure via: performanceMonitor.frameDropThresholdMs
  // int frameDropThresholdMs = 700;

  /// Shader jank threshold in milliseconds (default: 700ms)
  /// Reasoning: Shader 300ms + debug overhead
  /// Configure via: performanceMonitor.shaderJankThresholdMs
  // int shaderJankThresholdMs = 700;

  /// Severe frame drop threshold in milliseconds (default: 3000ms)
  /// Reasoning: Multiple shaders + debug overhead
  /// Configure via: performanceMonitor.severeFrameDropThresholdMs
  // int severeFrameDropThresholdMs = 3000;

  /// Slow startup threshold in milliseconds (default: 30000ms)
  /// Reasoning: Heavy app, slow emulator, JIT warmup
  /// Configure via: AutoLogger.slowStartupThreshold
  // int slowStartupThresholdMs = 30000;

  // ============================================================================
  // CONVENIENCE GETTERS (Duration format)
  // ============================================================================

  Duration get defaultTimeout => Duration(milliseconds: defaultTimeoutMs);
  Duration get stuckOperationThreshold => Duration(milliseconds: stuckOperationThresholdMs);
  Duration get loadingCheckInterval => Duration(milliseconds: loadingCheckIntervalMs);
  Duration get slowCallbackThreshold => Duration(milliseconds: slowCallbackThresholdMs);

  // ============================================================================
  // CONVENIENCE SETTERS (Duration format)
  // ============================================================================

  set defaultTimeout(Duration d) => defaultTimeoutMs = d.inMilliseconds;
  set stuckOperationThreshold(Duration d) => stuckOperationThresholdMs = d.inMilliseconds;
  set loadingCheckInterval(Duration d) => loadingCheckIntervalMs = d.inMilliseconds;
  set slowCallbackThreshold(Duration d) => slowCallbackThresholdMs = d.inMilliseconds;
}

/// Global config instance
final autoLoggerConfig = AutoLoggerConfig();

// Backwards compatibility aliases
@Deprecated('Use AutoLoggerConfig instead')
typedef DebugLoggingConfig = AutoLoggerConfig;

@Deprecated('Use autoLoggerConfig instead')
AutoLoggerConfig get debugLoggingConfig => autoLoggerConfig;
