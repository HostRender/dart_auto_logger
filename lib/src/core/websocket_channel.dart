import 'dart:async';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'logger.dart';

/// Cross-platform WebSocket wrapper with logging.
/// Works on ALL platforms (native + web).
///
/// Usage:
/// ```dart
/// final channel = LoggingWebSocketChannel.connect(Uri.parse('wss://example.com/ws'));
/// channel.stream.listen((message) => print('Received: $message'));
/// channel.sink.add('Hello');
/// await channel.sink.close();
/// ```
class LoggingWebSocketChannel {
  final WebSocketChannel _channel;
  final String _url;
  late final Stream<dynamic> _loggingStream;

  LoggingWebSocketChannel._(this._channel, this._url) {
    _loggingStream = _channel.stream.map((data) {
      final preview = data.toString();
      logger.log(
        level: LogLevel.debug,
        component: LogComponent.http,
        eventType: 'WS_RECEIVE',
        message: 'WS receive: ${preview.substring(0, preview.length.clamp(0, 100))}',
        metadata: {'url': _url, 'size': preview.length},
      );
      return data;
    });
  }

  /// Connect to a WebSocket server. Works on all platforms.
  static LoggingWebSocketChannel connect(Uri uri, {Iterable<String>? protocols}) {
    final url = uri.toString();
    logger.log(
      level: LogLevel.debug,
      component: LogComponent.http,
      eventType: 'WS_CONNECT_START',
      message: 'WebSocket connecting: $url',
      metadata: {'url': url},
    );

    try {
      final channel = WebSocketChannel.connect(uri, protocols: protocols);
      logger.log(
        level: LogLevel.info,
        component: LogComponent.http,
        eventType: 'WS_CONNECTED',
        message: 'WebSocket connected: $url',
        metadata: {'url': url},
      );
      return LoggingWebSocketChannel._(channel, url);
    } catch (e, st) {
      logger.problem(
        LogComponent.http,
        'WS_CONNECT_FAILED',
        'WebSocket connect failed: $url',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  /// The stream of messages from the server.
  Stream<dynamic> get stream => _loggingStream;

  /// The sink for sending messages to the server.
  LoggingWebSocketSink get sink => LoggingWebSocketSink._(_channel.sink, _url);

  /// The close code set when the WebSocket connection is closed.
  int? get closeCode => _channel.closeCode;

  /// The close reason set when the WebSocket connection is closed.
  String? get closeReason => _channel.closeReason;

  /// Returns a Future that completes when the connection is closed.
  Future<void> get ready => _channel.ready;
}

/// Logging wrapper for WebSocketSink.
class LoggingWebSocketSink implements WebSocketSink {
  final WebSocketSink _sink;
  final String _url;

  LoggingWebSocketSink._(this._sink, this._url);

  @override
  void add(dynamic data) {
    final preview = data.toString();
    logger.log(
      level: LogLevel.debug,
      component: LogComponent.http,
      eventType: 'WS_SEND',
      message: 'WS send: ${preview.substring(0, preview.length.clamp(0, 100))}',
      metadata: {'url': _url, 'size': preview.length},
    );
    _sink.add(data);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    logger.problem(
      LogComponent.http,
      'WS_SEND_ERROR',
      'WebSocket send error',
      error: error,
      stackTrace: stackTrace,
    );
    _sink.addError(error, stackTrace);
  }

  @override
  Future addStream(Stream stream) {
    return _sink.addStream(stream.map((data) {
      final preview = data.toString();
      logger.log(
        level: LogLevel.debug,
        component: LogComponent.http,
        eventType: 'WS_SEND',
        message: 'WS send (stream): ${preview.substring(0, preview.length.clamp(0, 100))}',
        metadata: {'url': _url, 'size': preview.length},
      );
      return data;
    }));
  }

  @override
  Future close([int? closeCode, String? closeReason]) {
    logger.log(
      level: LogLevel.info,
      component: LogComponent.http,
      eventType: 'WS_CLOSE',
      message: 'WebSocket closing: $_url',
      metadata: {'url': _url, 'code': closeCode, 'reason': closeReason},
    );
    return _sink.close(closeCode, closeReason);
  }

  @override
  Future get done => _sink.done;
}
