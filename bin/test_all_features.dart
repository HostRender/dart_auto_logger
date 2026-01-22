// Comprehensive test script for dart_auto_logger package
// Run with: dart run bin/test_all_features.dart
// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:io';
import 'package:dart_auto_logger/dart_auto_logger.dart';

Future<void> main() async {
  print('');
  print('╔════════════════════════════════════════════════════════════╗');
  print('║        DART_AUTO_LOGGER - COMPREHENSIVE TEST SUITE        ║');
  print('╚════════════════════════════════════════════════════════════╝');
  print('');

  // Run all tests within the logging zone
  await DartAutoLogger.runDart(() async {
    // Enable verbose logging
    logger.minLevel = LogLevel.debug;
    print('✓ Logger initialized with DEBUG level (verbose mode)');
    print('✓ Session ID: ${logger.sessionId}');
    print('');

    await testManualLogging();
    await testUserTrail();
    await testLoadingMonitor();
    await testTimeout();
    await testCorrelationIds();
    await testExceptions();
    await testValidation();
    await testSafeApi();
    await testTimerLogging();
    await testPrintCapture();
    await testErrorLogging();
    await testFileOperations();

    print('');
    print('╔════════════════════════════════════════════════════════════╗');
    print('║                  ALL TESTS COMPLETED                       ║');
    print('╚════════════════════════════════════════════════════════════╝');
    print('');
    print('Check the log output above for detailed logging from each test.');
    print('Look for log entries with format:');
    print('[TIME] [LEVEL] [SESSION] [CID] [COMPONENT] [EVENT] | MESSAGE | {METADATA}');
    print('');
  });
}

Future<void> testManualLogging() async {
  print('');
  print('━━━ Test 1: Manual Logging at All Levels ━━━');

  logger.log(
    level: LogLevel.debug,
    component: LogComponent.app,
    eventType: 'TEST_DEBUG',
    message: 'This is a DEBUG level log',
    metadata: {'testNumber': 1, 'category': 'manual_logging'},
  );
  print('  ✓ DEBUG log sent');

  logger.log(
    level: LogLevel.info,
    component: LogComponent.app,
    eventType: 'TEST_INFO',
    message: 'This is an INFO level log',
    metadata: {'testNumber': 2, 'category': 'manual_logging'},
  );
  print('  ✓ INFO log sent');

  logger.log(
    level: LogLevel.warn,
    component: LogComponent.http,
    eventType: 'TEST_WARN',
    message: 'This is a WARN level log',
    metadata: {'testNumber': 3, 'category': 'manual_logging'},
  );
  print('  ✓ WARN log sent');

  logger.log(
    level: LogLevel.error,
    component: LogComponent.file,
    eventType: 'TEST_ERROR',
    message: 'This is an ERROR level log',
    metadata: {'testNumber': 4, 'category': 'manual_logging'},
  );
  print('  ✓ ERROR log sent');

  // Test all components
  for (final component in LogComponent.values) {
    logger.log(
      level: LogLevel.debug,
      component: component,
      eventType: 'COMPONENT_TEST',
      message: 'Testing component: ${component.name}',
      metadata: {'component': component.name},
    );
  }
  print('  ✓ Tested all ${LogComponent.values.length} components');
}

Future<void> testUserTrail() async {
  print('');
  print('━━━ Test 2: User Trail Recording ━━━');

  userTrail.clear();
  print('  ✓ Trail cleared');

  userTrail.recordTap('LoginButton');
  print('  ✓ Recorded tap: LoginButton');

  userTrail.recordButton('SubmitButton');
  print('  ✓ Recorded button: SubmitButton');

  userTrail.recordInput('EmailField', length: 25);
  print('  ✓ Recorded input: EmailField (25 chars)');

  userTrail.recordScroll('UserList', 350.0);
  print('  ✓ Recorded scroll: UserList at offset 350');

  userTrail.recordNavigation('LoginScreen', 'DashboardScreen');
  print('  ✓ Recorded navigation: LoginScreen → DashboardScreen');

  userTrail.record('CUSTOM_ACTION', details: {'key': 'value', 'count': 42});
  print('  ✓ Recorded custom action with details');

  final trailData = userTrail.getRecentWithHash(10);
  print('  ✓ Trail has ${trailData.trail.length} items');
  print('  ✓ Trail hash: ${trailData.hash}');

  final recentActions = userTrail.getRecentActions(5);
  print('  ✓ Recent 5 actions retrieved: ${recentActions.length} items');
}

Future<void> testLoadingMonitor() async {
  print('');
  print('━━━ Test 3: Loading Monitor (Stuck Detection) ━━━');

  // Quick operation
  final quickResult = await loadingMonitor.track('quickDatabaseQuery', () async {
    await Future.delayed(const Duration(milliseconds: 50));
    return {'rows': 100};
  });
  print('  ✓ Quick operation completed: $quickResult');

  // Operation with custom threshold
  final customResult = await loadingMonitor.track(
    'apiCallWithCustomThreshold',
    () async {
      await Future.delayed(const Duration(milliseconds: 200));
      return 'API response';
    },
    threshold: const Duration(seconds: 5),
  );
  print('  ✓ Custom threshold operation completed: $customResult');

  // Check active operations (should be empty after completion)
  print('  ✓ Active operations: ${loadingMonitor.activeOperations.length}');

  // Configure stuck threshold
  loadingMonitor.stuckThreshold = const Duration(seconds: 8);
  print('  ✓ Stuck threshold set to 8 seconds');
}

Future<void> testTimeout() async {
  print('');
  print('━━━ Test 4: Timeout Detection ━━━');

  // Store original
  final originalTimeout = defaultTimeout;
  print('  ✓ Original default timeout: ${originalTimeout.inSeconds}s');

  // Set custom default
  defaultTimeout = const Duration(seconds: 10);
  print('  ✓ Default timeout changed to 10s');

  // Fast operation (should succeed)
  try {
    final result = await withTimeout('fastOperation', () async {
      await Future.delayed(const Duration(milliseconds: 100));
      return 'Fast result';
    });
    print('  ✓ Fast operation completed: $result');
  } catch (e) {
    print('  ✗ Fast operation failed unexpectedly: $e');
  }

  // Operation with custom timeout
  try {
    final result = await withTimeout(
      'customTimeoutOp',
      () async {
        await Future.delayed(const Duration(milliseconds: 50));
        return 'Custom timeout result';
      },
      timeout: const Duration(seconds: 5),
    );
    print('  ✓ Custom timeout operation completed: $result');
  } catch (e) {
    print('  ✗ Custom timeout operation failed: $e');
  }

  // Restore original
  defaultTimeout = originalTimeout;
  print('  ✓ Default timeout restored to ${originalTimeout.inSeconds}s');
}

Future<void> testCorrelationIds() async {
  print('');
  print('━━━ Test 5: Correlation IDs ━━━');

  print('  Current CID before: ${logger.currentCorrelationId}');

  // Manual correlation
  final cid1 = logger.startCorrelation();
  print('  ✓ Started correlation: $cid1');

  logger.log(
    level: LogLevel.info,
    component: LogComponent.http,
    eventType: 'CORRELATED_REQUEST',
    message: 'HTTP request with correlation',
    metadata: {'url': '/api/users'},
  );

  logger.endCorrelation();
  print('  ✓ Ended correlation');

  // Using withCorrelation helper
  await logger.withCorrelation(() async {
    final insideCid = logger.currentCorrelationId;
    print('  ✓ Inside withCorrelation: $insideCid');

    logger.log(
      level: LogLevel.info,
      component: LogComponent.app,
      eventType: 'INSIDE_CORRELATION',
      message: 'This log is inside correlation block',
      metadata: {},
    );

    // Nested correlation
    await logger.withCorrelation(() async {
      print('  ✓ Nested correlation: ${logger.currentCorrelationId}');
    });

    print('  ✓ Back to outer correlation: ${logger.currentCorrelationId}');
  });

  print('  ✓ After withCorrelation: ${logger.currentCorrelationId}');
}

Future<void> testExceptions() async {
  print('');
  print('━━━ Test 6: Custom Exception Types ━━━');

  // Test all 9 exception types
  // ignore: prefer_const_constructors
  final exceptions = <AppException>[
    const NetworkException('Connection refused', statusCode: 503, url: 'https://api.example.com'),
    const ValidationException('Invalid format', field: 'phoneNumber', invalidValue: 'abc'),
    const NotFoundException('Resource not found', resourceType: 'Order', resourceId: 'ORD-123'),
    const StateException('Invalid transition', expectedState: 'confirmed', actualState: 'pending'),
    AppTimeoutException('paymentProcessing', const Duration(seconds: 30)),
    const PermissionException('Access denied', permission: 'location'),
    const AuthenticationException('Session expired'),
    const StorageException('Write failed', path: '/data/cache/file.tmp'),
    const ParseException('Unexpected token', input: '{"incomplete":'),
  ];

  for (final exception in exceptions) {
    try {
      throw exception;
    } catch (e) {
      final type = e.runtimeType.toString().replaceAll('Exception', '');
      print('  ✓ $type: ${(e as AppException).message}');
    }
  }

  print('  ✓ All 9 exception types tested');
}

Future<void> testValidation() async {
  print('');
  print('━━━ Test 7: Validation Utilities ━━━');

  // Test all 9 validation methods
  try {
    final notNullResult = Validate.notNull<String>('value', 'testField');
    print('  ✓ notNull: $notNullResult');
  } catch (e) {
    print('  ✗ notNull failed: $e');
  }

  try {
    final notEmptyResult = Validate.notEmpty('hello world', 'stringField');
    print('  ✓ notEmpty: $notEmptyResult');
  } catch (e) {
    print('  ✗ notEmpty failed: $e');
  }

  try {
    final listResult = Validate.listNotEmpty([1, 2, 3], 'numberList');
    print('  ✓ listNotEmpty: ${listResult.length} items');
  } catch (e) {
    print('  ✗ listNotEmpty failed: $e');
  }

  try {
    final positiveResult = Validate.positive(42, 'age');
    print('  ✓ positive: $positiveResult');
  } catch (e) {
    print('  ✗ positive failed: $e');
  }

  try {
    final nonNegResult = Validate.nonNegative(0, 'count');
    print('  ✓ nonNegative: $nonNegResult');
  } catch (e) {
    print('  ✗ nonNegative failed: $e');
  }

  try {
    final rangeResult = Validate.inRange(50, 'percentage', 0, 100);
    print('  ✓ inRange(50, 0-100): $rangeResult');
  } catch (e) {
    print('  ✗ inRange failed: $e');
  }

  try {
    final percentResult = Validate.percentage(0.75, 'completion');
    print('  ✓ percentage: $percentResult');
  } catch (e) {
    print('  ✗ percentage failed: $e');
  }

  try {
    final emailResult = Validate.email('user@example.com', 'email');
    print('  ✓ email: $emailResult');
  } catch (e) {
    print('  ✗ email failed: $e');
  }

  try {
    Validate.isTrue(1 + 1 == 2, 'Math must work', field: 'equation');
    print('  ✓ isTrue: condition passed');
  } catch (e) {
    print('  ✗ isTrue failed: $e');
  }

  // Test validation failure
  try {
    Validate.positive(-5, 'shouldFail');
    print('  ✗ Should have thrown ValidationException');
  } catch (e) {
    print('  ✓ Validation correctly rejected negative value');
  }

  print('  ✓ All 9 validation utilities tested');
}

Future<void> testSafeApi() async {
  print('');
  print('━━━ Test 8: Safe API Utilities ━━━');

  // Test safeApiCall
  final apiResult = await safeApiCall('fetchUserData', () async {
    await Future.delayed(const Duration(milliseconds: 50));
    return {'id': 1, 'name': 'John Doe', 'email': 'john@example.com'};
  });
  print('  ✓ safeApiCall: ${apiResult['name']}');

  // Test parseJson
  final jsonString = '{"status":"success","data":{"count":42}}';
  final parsed = parseJson('parseApiResponse', jsonString, (json) {
    return {
      'status': json['status'],
      'count': json['data']['count'],
    };
  });
  print('  ✓ parseJson: status=${parsed['status']}, count=${parsed['count']}');

  // Test validateResponse - success
  try {
    validateResponse('userResponse', {'id': 1, 'name': 'Test', 'email': 'test@test.com'}, ['id', 'name', 'email']);
    print('  ✓ validateResponse: all required fields present');
  } catch (e) {
    print('  ✗ validateResponse failed: $e');
  }

  // Test validateResponse - failure
  try {
    validateResponse('incompleteResponse', {'id': 1}, ['id', 'name', 'email']);
    print('  ✗ Should have thrown for missing fields');
  } catch (e) {
    print('  ✓ validateResponse correctly rejected incomplete data');
  }

  // Test safeApiCall with error
  try {
    await safeApiCall('failingCall', () async {
      throw Exception('Simulated API error');
    });
    // ignore: dead_code
    print('  ✗ Should have thrown');
  } catch (e) {
    print('  ✓ safeApiCall correctly propagated error');
  }
}

Future<void> testTimerLogging() async {
  print('');
  print('━━━ Test 9: Timer Logging (Zone-based) ━━━');

  // Regular timer
  final completer1 = Completer<void>();
  Timer(const Duration(milliseconds: 100), () {
    print('  ✓ Regular timer fired (check logs for TIMER_CREATE and TIMER_FIRE)');
    completer1.complete();
  });
  print('  ✓ Regular timer created');

  await completer1.future;

  // Periodic timer
  int tickCount = 0;
  final completer2 = Completer<void>();
  Timer.periodic(const Duration(milliseconds: 50), (timer) {
    tickCount++;
    if (tickCount >= 3) {
      timer.cancel();
      print('  ✓ Periodic timer completed $tickCount ticks (check logs for PERIODIC_CREATE and PERIODIC_FIRE)');
      completer2.complete();
    }
  });
  print('  ✓ Periodic timer created');

  await completer2.future;
}

Future<void> testPrintCapture() async {
  print('');
  print('━━━ Test 10: Print Statement Capture ━━━');

  print('  This print statement is captured by zone logging!');
  print('  Check logs for PRINT event with timestamp');
  print('  ✓ Print capture tested');
}

Future<void> testErrorLogging() async {
  print('');
  print('━━━ Test 11: Error Logging Methods ━━━');

  // Test problem()
  logger.problem(
    LogComponent.http,
    'API_RATE_LIMITED',
    'Too many requests to API',
    metadata: {'endpoint': '/api/users', 'retryAfter': 60},
  );
  print('  ✓ problem() logged (⚠️PROBLEM marker)');

  // Test timeout()
  logger.timeout(
    LogComponent.http,
    'externalServiceCall',
    const Duration(seconds: 15),
    metadata: {'service': 'PaymentGateway'},
  );
  print('  ✓ timeout() logged (⏰TIMEOUT marker)');

  // Test stuck()
  logger.stuck(
    LogComponent.file,
    'databaseMigration',
    const Duration(seconds: 45),
    metadata: {'migration': 'v2.0'},
  );
  print('  ✓ stuck() logged (❌STUCK marker)');

  // Test crash()
  try {
    throw const FormatException('Invalid date format', '2024-13-45');
  } catch (e, st) {
    logger.crash(
      LogComponent.app,
      'Date parsing crashed',
      e,
      st,
      metadata: {'input': '2024-13-45'},
    );
    print('  ✓ crash() logged (🔴CRASH marker with stack trace)');
  }
}

Future<void> testFileOperations() async {
  print('');
  print('━━━ Test 12: File Operation Logging ━━━');

  final testDir = Directory.systemTemp.path;
  final testFile = File('$testDir/dart_debug_logging_test.txt');

  try {
    // Write file (auto-logged by IOOverrides)
    await testFile.writeAsString('Test content for logging\nLine 2\nLine 3');
    print('  ✓ File written (check logs for FILE_WRITE)');

    // Read file (auto-logged)
    final content = await testFile.readAsString();
    print('  ✓ File read: ${content.split('\n').length} lines (check logs for FILE_READ)');

    // Check file exists (auto-logged)
    final exists = await testFile.exists();
    print('  ✓ File exists: $exists');

    // Delete file (auto-logged)
    await testFile.delete();
    print('  ✓ File deleted (check logs for FILE_DELETE)');
  } catch (e) {
    print('  Note: File operations test skipped or failed: $e');
  }
}
