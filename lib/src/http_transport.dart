import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'client.dart' show defaultMaxMessageLength;
import 'errors.dart';
import 'transport.dart';

/// An [McpTransport] that posts every JSON-RPC message to an HTTP endpoint.
///
/// The server answers each POST with one JSON message, or with an empty 2xx body for
/// notifications. Non-2xx statuses raise [McpTransportError]. Bodies larger than
/// [maxResponseBytes] raise [McpProtocolError], and slow exchanges raise [McpTimeoutError].
final class HttpTransport implements McpTransport {
  /// Creates a transport that posts to [endpoint], an http or https URI.
  ///
  /// Pass [httpClient] to share a client; the transport then leaves it open on [close].
  /// Throws an [ArgumentError] for any other scheme.
  HttpTransport(
    this.endpoint, {
    HttpClient? httpClient,
    this.maxResponseBytes = defaultMaxMessageLength,
    this.requestTimeout = const Duration(seconds: 30),
  }) : _client = httpClient ?? HttpClient(),
       _ownsClient = httpClient == null,
       _controller = StreamController<String>() {
    if (endpoint.scheme != 'http' && endpoint.scheme != 'https') {
      throw ArgumentError.value(endpoint.scheme, 'endpoint', 'must be an http or https URI');
    }
  }

  /// The URI every message is posted to.
  final Uri endpoint;

  /// Upper bound for one response body, in bytes.
  final int maxResponseBytes;

  /// Time allowed for each POST, including reading its body.
  final Duration requestTimeout;

  final HttpClient _client;
  final bool _ownsClient;
  final StreamController<String> _controller;
  bool _closed = false;

  @override
  Stream<String> get incoming => _controller.stream;

  @override
  Future<void> send(String message) async {
    if (_closed) {
      throw McpTransportClosedError('HTTP transport is closed');
    }
    final body = await _post(message);
    if (body.trim().isEmpty) {
      return;
    }
    if (!_controller.isClosed) {
      _controller.add(body);
    }
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    if (_ownsClient) {
      _client.close(force: true);
    }
    unawaited(_controller.close());
  }

  Future<String> _post(String message) async {
    try {
      final request = await _client.postUrl(endpoint).timeout(requestTimeout);
      request.headers
        ..contentType = ContentType('application', 'json', charset: 'utf-8')
        ..set(HttpHeaders.acceptHeader, 'application/json');
      request.write(message);
      final response = await request.close().timeout(requestTimeout);
      final bytes = await _readBody(response).timeout(requestTimeout);
      if (response.statusCode < 200 || response.statusCode > 299) {
        throw McpTransportError('HTTP status ${response.statusCode}');
      }
      return _decode(bytes);
    } on TimeoutException {
      throw McpTimeoutError('HTTP exchange timed out');
    } on SocketException {
      throw McpTransportError('HTTP connection failed');
    } on HttpException {
      throw McpTransportError('HTTP request failed');
    }
  }

  Future<Uint8List> _readBody(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (builder.length + chunk.length > maxResponseBytes) {
        throw McpProtocolError('HTTP response exceeds $maxResponseBytes bytes');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  String _decode(List<int> bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw McpProtocolError('HTTP response is not valid UTF-8');
    }
  }
}
