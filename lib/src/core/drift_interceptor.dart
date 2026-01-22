/// Drift QueryInterceptor for automatic SQL query logging.
///
/// Usage:
/// ```dart
/// NativeDatabase.createInBackground(file).interceptWith(loggingQueryInterceptor)
/// ```
///
/// This intercepts ALL Drift database operations and logs them with our structured format.
library;

import 'dart:async';
import 'package:drift/drift.dart';
import 'logger.dart';
import 'user_trail.dart';
import 'loading_monitor.dart';
import 'http_overrides.dart';

/// Logging interceptor for Drift databases.
/// Automatically logs all SQL operations (SELECT, INSERT, UPDATE, DELETE)
/// with timing, row counts, and error details.
class LoggingQueryInterceptor extends QueryInterceptor {
  /// Tracks query start times for duration calculation
  final Map<int, DateTime> _queryStartTimes = {};
  final Map<int, String> _correlationIds = {};

  @override
  TransactionExecutor beginTransaction(QueryExecutor parent) {
    logger.log(
      level: LogLevel.debug,
      component: LogComponent.file,
      eventType: 'SQL_TRANSACTION_BEGIN',
      message: 'Transaction begin',
      metadata: {},
    );
    return super.beginTransaction(parent);
  }

  @override
  Future<void> commitTransaction(TransactionExecutor inner) async {
    final start = DateTime.now();
    try {
      await inner.send();
      final ms = DateTime.now().difference(start).inMilliseconds;
      logger.log(
        level: LogLevel.debug,
        component: LogComponent.file,
        eventType: 'SQL_TRANSACTION_COMMIT',
        message: 'Transaction commit (${ms}ms)',
        metadata: {'ms': ms},
      );
    } catch (e, st) {
      final trailData = userTrail.getRecentWithHash(20);
      logger.problem(
        LogComponent.file,
        'SQL_TRANSACTION_ERROR',
        'Transaction commit failed',
        error: e,
        stackTrace: st,
        metadata: {
          'operation': 'COMMIT',
          'userTrail': trailData.trail,
          'trailHash': trailData.hash,
          'pendingOps': loadingMonitor.activeOperations.toList(),
          'pendingHttp': pendingHttpRequests.keys.toList(),
          if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
          if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
        },
      );
      rethrow;
    }
  }

  @override
  Future<void> rollbackTransaction(TransactionExecutor inner) async {
    final start = DateTime.now();
    try {
      await inner.rollback();
      final ms = DateTime.now().difference(start).inMilliseconds;
      logger.log(
        level: LogLevel.warn,
        component: LogComponent.file,
        eventType: 'SQL_TRANSACTION_ROLLBACK',
        message: 'Transaction rollback (${ms}ms)',
        metadata: {'ms': ms},
      );
    } catch (e, st) {
      final trailData = userTrail.getRecentWithHash(20);
      logger.problem(
        LogComponent.file,
        'SQL_TRANSACTION_ERROR',
        'Transaction rollback failed',
        error: e,
        stackTrace: st,
        metadata: {
          'operation': 'ROLLBACK',
          'userTrail': trailData.trail,
          'trailHash': trailData.hash,
          'pendingOps': loadingMonitor.activeOperations.toList(),
          'pendingHttp': pendingHttpRequests.keys.toList(),
          if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
          if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
        },
      );
      rethrow;
    }
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final queryId = statement.hashCode ^ args.hashCode;
    final cid = logger.startCorrelation();
    _queryStartTimes[queryId] = DateTime.now();
    _correlationIds[queryId] = cid;

    logger.log(
      level: LogLevel.debug,
      component: LogComponent.file,
      eventType: 'SQL_SELECT_START',
      message: 'SELECT: ${_truncateSql(statement)}',
      metadata: {
        'sql': statement,
        'args': args.map((a) => a?.toString()).toList(),
      },
      correlationId: cid,
    );

    try {
      final result = await executor.runSelect(statement, args);
      final start = _queryStartTimes.remove(queryId);
      final ms = start != null ? DateTime.now().difference(start).inMilliseconds : 0;

      logger.log(
        level: ms > 100 ? LogLevel.warn : LogLevel.debug,
        component: LogComponent.file,
        eventType: 'SQL_SELECT_COMPLETE',
        message: 'SELECT done: ${result.length} rows (${ms}ms)',
        metadata: {
          'ms': ms,
          'rows': result.length,
        },
        correlationId: cid,
      );

      return result;
    } catch (e, st) {
      _queryStartTimes.remove(queryId);
      _logSqlError('SELECT', statement, args, e, st, cid);
      rethrow;
    } finally {
      _correlationIds.remove(queryId);
      logger.endCorrelation();
    }
  }

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final queryId = statement.hashCode ^ args.hashCode;
    final cid = logger.startCorrelation();
    _queryStartTimes[queryId] = DateTime.now();
    _correlationIds[queryId] = cid;

    logger.log(
      level: LogLevel.debug,
      component: LogComponent.file,
      eventType: 'SQL_INSERT_START',
      message: 'INSERT: ${_truncateSql(statement)}',
      metadata: {
        'sql': statement,
        'args': args.map((a) => a?.toString()).toList(),
      },
      correlationId: cid,
    );

    try {
      final result = await executor.runInsert(statement, args);
      final start = _queryStartTimes.remove(queryId);
      final ms = start != null ? DateTime.now().difference(start).inMilliseconds : 0;

      logger.log(
        level: ms > 100 ? LogLevel.warn : LogLevel.debug,
        component: LogComponent.file,
        eventType: 'SQL_INSERT_COMPLETE',
        message: 'INSERT done: id=$result (${ms}ms)',
        metadata: {
          'ms': ms,
          'insertId': result,
        },
        correlationId: cid,
      );

      return result;
    } catch (e, st) {
      _queryStartTimes.remove(queryId);
      _logSqlError('INSERT', statement, args, e, st, cid);
      rethrow;
    } finally {
      _correlationIds.remove(queryId);
      logger.endCorrelation();
    }
  }

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final queryId = statement.hashCode ^ args.hashCode;
    final cid = logger.startCorrelation();
    _queryStartTimes[queryId] = DateTime.now();
    _correlationIds[queryId] = cid;

    logger.log(
      level: LogLevel.debug,
      component: LogComponent.file,
      eventType: 'SQL_UPDATE_START',
      message: 'UPDATE: ${_truncateSql(statement)}',
      metadata: {
        'sql': statement,
        'args': args.map((a) => a?.toString()).toList(),
      },
      correlationId: cid,
    );

    try {
      final result = await executor.runUpdate(statement, args);
      final start = _queryStartTimes.remove(queryId);
      final ms = start != null ? DateTime.now().difference(start).inMilliseconds : 0;

      logger.log(
        level: ms > 100 ? LogLevel.warn : LogLevel.debug,
        component: LogComponent.file,
        eventType: 'SQL_UPDATE_COMPLETE',
        message: 'UPDATE done: $result rows (${ms}ms)',
        metadata: {
          'ms': ms,
          'rowsAffected': result,
        },
        correlationId: cid,
      );

      return result;
    } catch (e, st) {
      _queryStartTimes.remove(queryId);
      _logSqlError('UPDATE', statement, args, e, st, cid);
      rethrow;
    } finally {
      _correlationIds.remove(queryId);
      logger.endCorrelation();
    }
  }

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final queryId = statement.hashCode ^ args.hashCode;
    final cid = logger.startCorrelation();
    _queryStartTimes[queryId] = DateTime.now();
    _correlationIds[queryId] = cid;

    logger.log(
      level: LogLevel.debug,
      component: LogComponent.file,
      eventType: 'SQL_DELETE_START',
      message: 'DELETE: ${_truncateSql(statement)}',
      metadata: {
        'sql': statement,
        'args': args.map((a) => a?.toString()).toList(),
      },
      correlationId: cid,
    );

    try {
      final result = await executor.runDelete(statement, args);
      final start = _queryStartTimes.remove(queryId);
      final ms = start != null ? DateTime.now().difference(start).inMilliseconds : 0;

      logger.log(
        level: ms > 100 ? LogLevel.warn : LogLevel.debug,
        component: LogComponent.file,
        eventType: 'SQL_DELETE_COMPLETE',
        message: 'DELETE done: $result rows (${ms}ms)',
        metadata: {
          'ms': ms,
          'rowsAffected': result,
        },
        correlationId: cid,
      );

      return result;
    } catch (e, st) {
      _queryStartTimes.remove(queryId);
      _logSqlError('DELETE', statement, args, e, st, cid);
      rethrow;
    } finally {
      _correlationIds.remove(queryId);
      logger.endCorrelation();
    }
  }

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final queryId = statement.hashCode ^ args.hashCode;
    final cid = logger.startCorrelation();
    _queryStartTimes[queryId] = DateTime.now();
    _correlationIds[queryId] = cid;

    logger.log(
      level: LogLevel.debug,
      component: LogComponent.file,
      eventType: 'SQL_CUSTOM_START',
      message: 'SQL: ${_truncateSql(statement)}',
      metadata: {
        'sql': statement,
        'args': args.map((a) => a?.toString()).toList(),
      },
      correlationId: cid,
    );

    try {
      await executor.runCustom(statement, args);
      final start = _queryStartTimes.remove(queryId);
      final ms = start != null ? DateTime.now().difference(start).inMilliseconds : 0;

      logger.log(
        level: ms > 100 ? LogLevel.warn : LogLevel.debug,
        component: LogComponent.file,
        eventType: 'SQL_CUSTOM_COMPLETE',
        message: 'SQL done (${ms}ms)',
        metadata: {'ms': ms},
        correlationId: cid,
      );
    } catch (e, st) {
      _queryStartTimes.remove(queryId);
      _logSqlError('CUSTOM', statement, args, e, st, cid);
      rethrow;
    } finally {
      _correlationIds.remove(queryId);
      logger.endCorrelation();
    }
  }

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) async {
    final cid = logger.startCorrelation();
    final start = DateTime.now();

    logger.log(
      level: LogLevel.debug,
      component: LogComponent.file,
      eventType: 'SQL_BATCH_START',
      message: 'Batch: ${statements.statements.length} statements',
      metadata: {
        'count': statements.statements.length,
        'statements': statements.statements.take(5).toList(),
      },
      correlationId: cid,
    );

    try {
      await executor.runBatched(statements);
      final ms = DateTime.now().difference(start).inMilliseconds;

      logger.log(
        level: ms > 500 ? LogLevel.warn : LogLevel.debug,
        component: LogComponent.file,
        eventType: 'SQL_BATCH_COMPLETE',
        message: 'Batch done: ${statements.statements.length} statements (${ms}ms)',
        metadata: {
          'ms': ms,
          'count': statements.statements.length,
        },
        correlationId: cid,
      );
    } catch (e, st) {
      final trailData = userTrail.getRecentWithHash(20);
      logger.problem(
        LogComponent.file,
        'SQL_BATCH_ERROR',
        'Batch failed',
        error: e,
        stackTrace: st,
        metadata: {
          'count': statements.statements.length,
          'statements': statements.statements.take(5).toList(),
          'userTrail': trailData.trail,
          'trailHash': trailData.hash,
          'pendingOps': loadingMonitor.activeOperations.toList(),
          'pendingHttp': pendingHttpRequests.keys.toList(),
          if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
          if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
        },
      );
      rethrow;
    } finally {
      logger.endCorrelation();
    }
  }

  /// Truncate SQL for log message (full SQL is in metadata)
  String _truncateSql(String sql) {
    if (sql.length <= 80) return sql;
    return '${sql.substring(0, 77)}...';
  }

  /// Log SQL error with full context
  void _logSqlError(
    String operation,
    String statement,
    List<Object?> args,
    Object error,
    StackTrace stackTrace,
    String? correlationId,
  ) {
    final trailData = userTrail.getRecentWithHash(20);
    logger.problem(
      LogComponent.file,
      'SQL_ERROR',
      '$operation failed: ${error.toString().substring(0, error.toString().length.clamp(0, 100))}',
      error: error,
      stackTrace: stackTrace,
      metadata: {
        'operation': operation,
        'sql': statement,
        'args': args.map((a) => a?.toString()).toList(),
        'userTrail': trailData.trail,
        'trailHash': trailData.hash,
        'pendingOps': loadingMonitor.activeOperations.toList(),
        'pendingHttp': pendingHttpRequests.keys.toList(),
        if (logger.getRouteStack != null) 'routeStack': logger.getRouteStack!(),
        if (logger.getStateSnapshot != null) 'state': logger.getStateSnapshot!(),
      },
    );
  }
}

/// Global instance of LoggingQueryInterceptor for easy use.
///
/// Usage:
/// ```dart
/// NativeDatabase.createInBackground(file).interceptWith(loggingQueryInterceptor)
/// ```
final loggingQueryInterceptor = LoggingQueryInterceptor();
