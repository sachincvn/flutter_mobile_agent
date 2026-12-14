import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../copilot.dart';

const _keepPerPage = 12;
const _maxBody = 2 * 1024 * 1024;
const _budget = 32000;
const _maxString = 300;
final _secret = RegExp(r'pass|token|secret|otp|auth|cookie|session|apikey|api_key', caseSensitive: false);

/// One JSON response a page loaded from the app's own server, kept on the phone until the
/// copilot is asked about it.
class Loaded {
  Loaded(this.id, this.source, this.bytes);
  final String id;
  final String source;
  final List<int> bytes;
  late final Object? json = _decode(bytes);

  /// What the snapshot lists: enough for the backend to pick which to read.
  late final Map<String, Object?> summary = _summary();

  Map<String, Object?> _summary() {
    final rows = _rows(json);
    final first = rows != null && rows.isNotEmpty ? rows.first : json;
    return {
      'id': id,
      'source': source,
      if (rows != null) 'items': rows.length,
      'tokens': (jsonEncode(shrink(json)).length / 4).round(),
      'fields': first is Map ? first.keys.take(15).map((k) => '$k').toList() : const <String>[],
    };
  }
}

/// Keeps the JSON each page loads through `HttpClient` (Dio and `http` use it), keyed by
/// the page that was on top, so the copilot can read it on request. Nothing leaves the
/// phone until the backend asks for an entry with a `read` command.
class PageData extends HttpOverrides {
  PageData(this._previous);
  final HttpOverrides? _previous;

  static final _byPage = Expando<List<Loaded>>();
  static final _app = Object();
  static int _next = 0;

  /// The page a response belongs to: the route on top when the request was sent.
  @visibleForTesting
  static Object Function() currentPage = () {
    final routes = MusoCopilot.observer.visible;
    return routes.isEmpty ? _app : routes.last;
  };

  /// Pages whose data the copilot may read now: the top page and anything above it.
  @visibleForTesting
  static List<Object> Function() visiblePages = () => [_app, ...MusoCopilot.observer.visible];

  static void install() {
    if (HttpOverrides.current is PageData) return;
    HttpOverrides.global = PageData(HttpOverrides.current);
  }

  static List<Loaded> get current => [for (final p in visiblePages()) ...?_byPage[p]];

  static Loaded? byId(String id) {
    for (final l in current) {
      if (l.id == id) return l;
    }
    return null;
  }

  static void _keep(Object page, String source, List<int> bytes) {
    final list = _byPage[page] ??= [];
    list.removeWhere((l) => l.source == source);
    list.add(Loaded('d${++_next}', source, bytes));
    if (list.length > _keepPerPage) list.removeAt(0);
  }

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _Client(_previous?.createHttpClient(context) ?? super.createHttpClient(context));
}

Object? _decode(List<int> bytes) {
  try {
    return jsonDecode(utf8.decode(bytes, allowMalformed: true));
  } catch (_) {
    return null;
  }
}

/// The longest list in the body (the rows of a list or history), if any.
List<Object?>? _rows(Object? json) {
  if (json is List) return json;
  if (json is! Map) return null;
  List<Object?>? best;
  for (final v in json.values) {
    final rows = v is List ? v : (v is Map ? _rows(v) : null);
    if (rows != null && rows.length > (best?.length ?? 0)) best = rows;
  }
  return best;
}

/// The body as the backend gets it: secrets hidden, empty values and long text cut, and
/// lists shortened until it fits the budget.
Object? shrink(Object? json) {
  for (final n in const [1000, 200, 100, 50, 25, 10, 5, 2]) {
    final out = _shrink(json, n);
    if (jsonEncode(out).length <= _budget || n == 2) return out;
  }
  return null;
}

Object? _shrink(Object? v, int maxItems) {
  if (v is Map) {
    return {
      for (final e in v.entries)
        if (!_empty(e.value))
          '${e.key}': _secret.hasMatch('${e.key}') ? '(hidden)' : _shrink(e.value, maxItems),
    };
  }
  if (v is List) {
    final kept = [for (final x in v.take(maxItems)) _shrink(x, maxItems)];
    return v.length > maxItems ? [...kept, '(+${v.length - maxItems} more)'] : kept;
  }
  if (v is String && v.length > _maxString) return '${v.substring(0, _maxString)}…';
  return v;
}

bool _empty(Object? v) => v == null || v == '' || (v is List && v.isEmpty) || (v is Map && v.isEmpty);

class _Client implements HttpClient {
  _Client(this._inner);
  final HttpClient _inner;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _Request(await _inner.openUrl(method, url), PageData.currentPage());

  @override
  Future<HttpClientRequest> open(String method, String host, int port, String path) =>
      openUrl(method, Uri(scheme: 'http', host: host, port: port).resolve(path));

  @override
  Future<HttpClientRequest> get(String host, int port, String path) => open('GET', host, port, path);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  Future<HttpClientRequest> post(String host, int port, String path) => open('POST', host, port, path);
  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override
  Future<HttpClientRequest> put(String host, int port, String path) => open('PUT', host, port, path);
  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);
  @override
  Future<HttpClientRequest> delete(String host, int port, String path) => open('DELETE', host, port, path);
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);
  @override
  Future<HttpClientRequest> patch(String host, int port, String path) => open('PATCH', host, port, path);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);
  @override
  Future<HttpClientRequest> head(String host, int port, String path) => open('HEAD', host, port, path);
  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);

  @override
  Duration get idleTimeout => _inner.idleTimeout;
  @override
  set idleTimeout(Duration v) => _inner.idleTimeout = v;
  @override
  Duration? get connectionTimeout => _inner.connectionTimeout;
  @override
  set connectionTimeout(Duration? v) => _inner.connectionTimeout = v;
  @override
  int? get maxConnectionsPerHost => _inner.maxConnectionsPerHost;
  @override
  set maxConnectionsPerHost(int? v) => _inner.maxConnectionsPerHost = v;
  @override
  bool get autoUncompress => _inner.autoUncompress;
  @override
  set autoUncompress(bool v) => _inner.autoUncompress = v;
  @override
  String? get userAgent => _inner.userAgent;
  @override
  set userAgent(String? v) => _inner.userAgent = v;
  @override
  set authenticate(Future<bool> Function(Uri url, String scheme, String? realm)? f) => _inner.authenticate = f;
  @override
  void addCredentials(Uri url, String realm, HttpClientCredentials credentials) =>
      _inner.addCredentials(url, realm, credentials);
  @override
  set connectionFactory(Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)? f) =>
      _inner.connectionFactory = f;
  @override
  set findProxy(String Function(Uri url)? f) => _inner.findProxy = f;
  @override
  set authenticateProxy(Future<bool> Function(String host, int port, String scheme, String? realm)? f) =>
      _inner.authenticateProxy = f;
  @override
  void addProxyCredentials(String host, int port, String realm, HttpClientCredentials credentials) =>
      _inner.addProxyCredentials(host, port, realm, credentials);
  @override
  set badCertificateCallback(bool Function(X509Certificate cert, String host, int port)? callback) =>
      _inner.badCertificateCallback = callback;
  @override
  set keyLog(Function(String line)? callback) => _inner.keyLog = callback;
  @override
  void close({bool force = false}) => _inner.close(force: force);
}

class _Request implements HttpClientRequest {
  _Request(this._inner, this._page);
  final HttpClientRequest _inner;
  final Object _page;

  @override
  Future<HttpClientResponse> close() async => _watch(await _inner.close());

  @override
  Future<HttpClientResponse> get done => _inner.done.then(_watch);

  HttpClientResponse _watch(HttpClientResponse response) {
    final type = response.headers.contentType?.mimeType ?? '';
    final ours = MusoCopilot.serverUrl.isNotEmpty && uri.host == Uri.tryParse(MusoCopilot.serverUrl)?.host;
    if (!type.contains('json') || ours || response.compressionState == HttpClientResponseCompressionState.compressed) {
      return response;
    }
    return _Response(response, (bytes) => PageData._keep(_page, '$method ${_source(uri)}', bytes));
  }

  @override
  bool get persistentConnection => _inner.persistentConnection;
  @override
  set persistentConnection(bool v) => _inner.persistentConnection = v;
  @override
  bool get followRedirects => _inner.followRedirects;
  @override
  set followRedirects(bool v) => _inner.followRedirects = v;
  @override
  int get maxRedirects => _inner.maxRedirects;
  @override
  set maxRedirects(int v) => _inner.maxRedirects = v;
  @override
  int get contentLength => _inner.contentLength;
  @override
  set contentLength(int v) => _inner.contentLength = v;
  @override
  bool get bufferOutput => _inner.bufferOutput;
  @override
  set bufferOutput(bool v) => _inner.bufferOutput = v;
  @override
  Encoding get encoding => _inner.encoding;
  @override
  set encoding(Encoding v) => _inner.encoding = v;
  @override
  String get method => _inner.method;
  @override
  Uri get uri => _inner.uri;
  @override
  HttpHeaders get headers => _inner.headers;
  @override
  List<Cookie> get cookies => _inner.cookies;
  @override
  HttpConnectionInfo? get connectionInfo => _inner.connectionInfo;
  @override
  void abort([Object? exception, StackTrace? stackTrace]) => _inner.abort(exception, stackTrace);
  @override
  void add(List<int> data) => _inner.add(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) => _inner.addError(error, stackTrace);
  @override
  Future<void> addStream(Stream<List<int>> stream) => _inner.addStream(stream);
  @override
  Future<void> flush() => _inner.flush();
  @override
  void write(Object? object) => _inner.write(object);
  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) => _inner.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _inner.writeCharCode(charCode);
  @override
  void writeln([Object? object = '']) => _inner.writeln(object);
}

String _source(Uri uri) {
  final s = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
  return s.length > 120 ? '${s.substring(0, 120)}…' : s;
}

class _Response extends StreamView<List<int>> implements HttpClientResponse {
  _Response(this._inner, void Function(List<int>) keep) : super(_tee(_inner, keep));
  final HttpClientResponse _inner;

  static Stream<List<int>> _tee(Stream<List<int>> body, void Function(List<int>) keep) {
    final bytes = <int>[];
    var tooBig = false;
    return body.transform(StreamTransformer.fromHandlers(
      handleData: (chunk, sink) {
        if (!tooBig) {
          bytes.addAll(chunk);
          tooBig = bytes.length > _maxBody;
        }
        sink.add(chunk);
      },
      handleDone: (sink) {
        if (!tooBig) keep(bytes);
        sink.close();
      },
    ));
  }

  @override
  int get statusCode => _inner.statusCode;
  @override
  String get reasonPhrase => _inner.reasonPhrase;
  @override
  int get contentLength => _inner.contentLength;
  @override
  HttpClientResponseCompressionState get compressionState => _inner.compressionState;
  @override
  bool get persistentConnection => _inner.persistentConnection;
  @override
  bool get isRedirect => _inner.isRedirect;
  @override
  List<RedirectInfo> get redirects => _inner.redirects;
  @override
  Future<HttpClientResponse> redirect([String? method, Uri? url, bool? followLoops]) =>
      _inner.redirect(method, url, followLoops);
  @override
  HttpHeaders get headers => _inner.headers;
  @override
  Future<Socket> detachSocket() => _inner.detachSocket();
  @override
  List<Cookie> get cookies => _inner.cookies;
  @override
  X509Certificate? get certificate => _inner.certificate;
  @override
  HttpConnectionInfo? get connectionInfo => _inner.connectionInfo;
}
