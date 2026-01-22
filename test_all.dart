// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:io';
import 'package:dart_auto_logger/dart_auto_logger.dart';

void main() async {
  print('=== Testing dart_auto_logger ===\n');

  await DartAutoLogger.runDart(() async {
    print('1. Basic logging test...');
    logger.log(
      level: LogLevel.info,
      component: LogComponent.app,
      eventType: 'TEST_START',
      message: 'Test started',
      metadata: {'test': 'dart_auto_logger'},
    );

    print('2. Warning log test...');
    logger.log(
      level: LogLevel.warn,
      component: LogComponent.app,
      eventType: 'TEST_WARN',
      message: 'This is a warning',
    );

    print('3. Problem logging test...');
    try {
      throw Exception('Test exception');
    } catch (e, st) {
      logger.problem(
        LogComponent.app,
        'TEST_ERROR',
        'Test error occurred',
        error: e,
        stackTrace: st,
      );
    }

    print('4. User trail test...');
    userTrail.record('ACTION', details: {'button': 'test'});
    final trail = userTrail.getRecentWithHash(5);
    print('   Trail hash: ${trail.hash}');

    print('5. Loading monitor test...');
    final result = await loadingMonitor.track(
      'TestOperation',
      () async {
        await Future.delayed(const Duration(milliseconds: 200));
        return 'Success';
      },
    );
    print('   Result: $result');

    print('6. Correlation ID test...');
    final cid = logger.startCorrelation();
    print('   Correlation ID: $cid');
    logger.endCorrelation();

    print('7. HTTP request test...');
    try {
      final client = HttpClient();
      final request = await client.getUrl(Uri.parse('https://httpbin.org/get'));
      final response = await request.close();
      print('   HTTP status: ${response.statusCode}');
      client.close();
    } catch (e) {
      print('   HTTP error: $e');
    }

    print('8. Validation test...');
    try {
      Validate.notNull('test', 'field');
      Validate.notEmpty('hello', 'text');
      Validate.positive(5, 'count');
      print('   Validation passed');
    } catch (e) {
      print('   Validation error: $e');
    }

    print('9. Exception types test...');
    // ignore: prefer_const_constructors
    final exceptions = [
      // ignore: prefer_const_constructors
      NetworkException('Network failed', statusCode: 500),
      // ignore: prefer_const_constructors
      ValidationException('Invalid', field: 'email'),
      // ignore: prefer_const_constructors
      AppTimeoutException('API', const Duration(seconds: 30)),
    ];
    for (final e in exceptions) {
      print('   ${e.runtimeType}: ${e.message}');
    }

    print('10. Timeout wrapper test...');
    try {
      final timeoutResult = await withTimeout(
        'QuickOp',
        () async {
          await Future.delayed(const Duration(milliseconds: 100));
          return 'Fast';
        },
        timeout: const Duration(seconds: 5),
      );
      print('    Result: $timeoutResult');
    } catch (e) {
      print('    Timeout error: $e');
    }

    print('\n=== All tests complete ===');
    print('Session ID: ${logger.sessionId}');

    return 'Done';
  });
}
