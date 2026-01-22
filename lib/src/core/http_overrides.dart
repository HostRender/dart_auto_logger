import 'dart:convert';
import 'dart:io';
import 'logger.dart';

/// Tracks pending HTTP requests for stuck detection
final pendingHttpRequests = <String, DateTime>{};

/// Logging HTTP overrides that preserves any existing HttpOverrides.
///
/// If there's an existing HttpOverrides.global set before this is initialized,
/// it will be preserved and chained so both work together.
class LoggingHttpOverrides extends HttpOverrides {
  /// The existing override that was set before us (if any)
  final HttpOverrides? _previousOverrides;

  /// Create logging overrides, optionally chaining to existing overrides
  LoggingHttpOverrides([this._previousOverrides]);

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    // If there was a previous override, use its client, otherwise use the default
    final previous = _previousOverrides;
    final client = previous != null
        ? previous.createHttpClient(context)
        : super.createHttpClient(context);
    return _LoggingHttpClient(client);
  }

  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) {
    // Use previous override's proxy logic if it exists
    final previous = _previousOverrides;
    final proxy = previous != null
        ? previous.findProxyFromEnvironment(url, environment)
        : super.findProxyFromEnvironment(url, environment);
    if (proxy != 'DIRECT') {
      logger.log(level: LogLevel.debug, component: LogComponent.http, eventType: 'PROXY_CONFIG',
          message: 'Proxy for ${url.host}: $proxy', metadata: {'url': url.toString(), 'proxy': proxy});
    }
    return proxy;
  }
}

class _LoggingHttpClient implements HttpClient {
  final HttpClient _inner;
  _LoggingHttpClient(this._inner);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    final start = DateTime.now();
    final cid = logger.startCorrelation();
    final requestKey = '$method ${url.toString()}';
    pendingHttpRequests[requestKey] = start;
    logger.log(level: LogLevel.debug, component: LogComponent.http, eventType: 'HTTP_START',
        message: '$method ${url.toString()}', metadata: {'method': method, 'url': url.toString()}, correlationId: cid);
    try {
      final request = await _inner.openUrl(method, url);
      return _LoggingHttpClientRequest(request, method, url, start, cid, requestKey);
    } catch (e, st) {
      pendingHttpRequests.remove(requestKey);
      logger.problem(LogComponent.http, 'HTTP_ERROR', '$method ${url.toString()} failed', error: e, stackTrace: st);
      logger.endCorrelation();
      rethrow;
    }
  }

  @override Future<HttpClientRequest> open(String method, String host, int port, String path) => openUrl(method, Uri(scheme: 'http', host: host, port: port, path: path));
  @override Future<HttpClientRequest> get(String host, int port, String path) => open('GET', host, port, path);
  @override Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override Future<HttpClientRequest> post(String host, int port, String path) => open('POST', host, port, path);
  @override Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override Future<HttpClientRequest> put(String host, int port, String path) => open('PUT', host, port, path);
  @override Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);
  @override Future<HttpClientRequest> delete(String host, int port, String path) => open('DELETE', host, port, path);
  @override Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);
  @override Future<HttpClientRequest> patch(String host, int port, String path) => open('PATCH', host, port, path);
  @override Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);
  @override Future<HttpClientRequest> head(String host, int port, String path) => open('HEAD', host, port, path);
  @override Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);

  @override set autoUncompress(bool value) => _inner.autoUncompress = value;
  @override bool get autoUncompress => _inner.autoUncompress;
  @override set connectionTimeout(Duration? value) => _inner.connectionTimeout = value;
  @override Duration? get connectionTimeout => _inner.connectionTimeout;
  @override set idleTimeout(Duration value) => _inner.idleTimeout = value;
  @override Duration get idleTimeout => _inner.idleTimeout;
  @override set maxConnectionsPerHost(int? value) => _inner.maxConnectionsPerHost = value;
  @override int? get maxConnectionsPerHost => _inner.maxConnectionsPerHost;
  @override set userAgent(String? value) => _inner.userAgent = value;
  @override String? get userAgent => _inner.userAgent;
  @override set authenticate(Future<bool> Function(Uri, String, String?)? f) => _inner.authenticate = f;
  @override set authenticateProxy(Future<bool> Function(String, int, String, String?)? f) => _inner.authenticateProxy = f;
  @override set badCertificateCallback(bool Function(X509Certificate, String, int)? callback) {
    _inner.badCertificateCallback = callback == null ? null : (cert, host, port) {
      final result = callback(cert, host, port);
      if (!result) logger.problem(LogComponent.http, 'SSL_CERT_REJECTED', 'Bad certificate for $host:$port');
      return result;
    };
  }
  @override set findProxy(String Function(Uri)? f) => _inner.findProxy = f;
  @override set connectionFactory(Future<ConnectionTask<Socket>> Function(Uri, String?, int?)? f) => _inner.connectionFactory = f;
  @override set keyLog(Function(String)? f) => _inner.keyLog = f;
  @override void addCredentials(Uri url, String realm, HttpClientCredentials credentials) => _inner.addCredentials(url, realm, credentials);
  @override void addProxyCredentials(String host, int port, String realm, HttpClientCredentials credentials) => _inner.addProxyCredentials(host, port, realm, credentials);
  @override void close({bool force = false}) => _inner.close(force: force);
}

class _LoggingHttpClientRequest implements HttpClientRequest {
  final HttpClientRequest _inner;
  final String _method;
  final Uri _url;
  final DateTime _start;
  final String _cid;
  final String _requestKey;
  _LoggingHttpClientRequest(this._inner, this._method, this._url, this._start, this._cid, this._requestKey);

  @override
  Future<HttpClientResponse> close() async {
    try {
      final response = await _inner.close();
      final duration = DateTime.now().difference(_start).inMilliseconds;
      pendingHttpRequests.remove(_requestKey);
      logger.log(level: response.statusCode >= 400 ? LogLevel.error : LogLevel.debug,
          component: LogComponent.http, eventType: 'HTTP_COMPLETE',
          message: '$_method ${_url.toString()} ${response.statusCode} ${duration}ms',
          metadata: {'method': _method, 'url': _url.toString(), 'status': response.statusCode, 'ms': duration},
          correlationId: _cid);
      logger.endCorrelation();
      return response;
    } catch (e, st) {
      pendingHttpRequests.remove(_requestKey);
      logger.problem(LogComponent.http, 'HTTP_ERROR', '$_method ${_url.toString()} failed', error: e, stackTrace: st);
      logger.endCorrelation();
      rethrow;
    }
  }

  @override Uri get uri => _inner.uri;
  @override String get method => _inner.method;
  @override int get contentLength => _inner.contentLength;
  @override set contentLength(int value) => _inner.contentLength = value;
  @override bool get persistentConnection => _inner.persistentConnection;
  @override set persistentConnection(bool value) => _inner.persistentConnection = value;
  @override bool get followRedirects => _inner.followRedirects;
  @override set followRedirects(bool value) => _inner.followRedirects = value;
  @override int get maxRedirects => _inner.maxRedirects;
  @override set maxRedirects(int value) => _inner.maxRedirects = value;
  @override bool get bufferOutput => _inner.bufferOutput;
  @override set bufferOutput(bool value) => _inner.bufferOutput = value;
  @override HttpHeaders get headers => _inner.headers;
  @override List<Cookie> get cookies => _inner.cookies;
  @override HttpConnectionInfo? get connectionInfo => _inner.connectionInfo;
  @override Encoding get encoding => _inner.encoding;
  @override set encoding(Encoding value) => _inner.encoding = value;
  @override void add(List<int> data) => _inner.add(data);
  @override void addError(Object error, [StackTrace? stackTrace]) => _inner.addError(error, stackTrace);
  @override Future addStream(Stream<List<int>> stream) => _inner.addStream(stream);
  @override Future flush() => _inner.flush();
  @override void write(Object? object) => _inner.write(object);
  @override void writeAll(Iterable objects, [String separator = '']) => _inner.writeAll(objects, separator);
  @override void writeCharCode(int charCode) => _inner.writeCharCode(charCode);
  @override void writeln([Object? object = '']) => _inner.writeln(object);
  @override Future<HttpClientResponse> get done => _inner.done;
  @override void abort([Object? exception, StackTrace? stackTrace]) => _inner.abort(exception, stackTrace);
}
