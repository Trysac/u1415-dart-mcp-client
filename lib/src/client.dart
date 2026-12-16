import 'dart:async';
import 'dart:convert';

import 'errors.dart';
import 'json_guard.dart';
import 'models.dart';
import 'transport.dart';

/// The MCP protocol revision this client negotiates.
const String mcpProtocolVersion = '2024-11-05';

/// Default upper bound, in UTF-16 code units, for one incoming JSON-RPC message.
const int defaultMaxMessageLength = 1048576;

/// Maximum number of tools accepted from one `tools/list` result.
const int maxToolsPerList = 1000;

/// Maximum number of content items accepted from one `tools/call` result.
const int maxContentItems = 1000;

const String _clientClosedMessage = 'MCP client is closed';

/// A minimal MCP client that speaks JSON-RPC 2.0 over an [McpTransport].
///
/// Call [initialize] before the other methods. A request fails with [McpTimeoutError]
/// after [timeout], with [JsonRpcError] when the server answers with an error object,
/// with [McpProtocolError] when an answer breaks the protocol, and with
/// [McpTransportClosedError] when the transport ends before an answer arrives.
final class McpClient {
  /// Creates a client over [_transport].
  ///
  /// [maxMessageLength] bounds every incoming message in UTF-16 code units. Throws an
  /// [ArgumentError] when it is smaller than 1.
  McpClient(
    this._transport, {
    this.timeout = const Duration(seconds: 30),
    this.maxMessageLength = defaultMaxMessageLength,
    this.clientName = 'dart-mcp-client',
    this.clientVersion = '0.1.0',
  }) {
    if (maxMessageLength < 1) {
      throw ArgumentError.value(maxMessageLength, 'maxMessageLength', 'must be at least 1');
    }
    _subscription = _transport.incoming.listen(_onMessage, onError: _onTransportError, onDone: _onTransportDone);
  }

  /// Time allowed for each request to receive its answer.
  final Duration timeout;

  /// Upper bound for one incoming message, in UTF-16 code units.
  final int maxMessageLength;

  /// Client name sent in the `initialize` request.
  final String clientName;

  /// Client version sent in the `initialize` request.
  final String clientVersion;

  final McpTransport _transport;
  final Map<int, Completer<Object?>> _pending = <int, Completer<Object?>>{};
  late final StreamSubscription<String> _subscription;
  int _nextId = 1;
  bool _closed = false;
  bool _transportDone = false;

  /// Performs the MCP handshake: `initialize`, then `notifications/initialized`.
  ///
  /// Throws [McpProtocolError] when the server negotiates another protocol version.
  Future<void> initialize() async {
    final result = _asObject(
      await _request('initialize', <String, Object?>{
        'protocolVersion': mcpProtocolVersion,
        'capabilities': <String, Object?>{},
        'clientInfo': <String, Object?>{'name': clientName, 'version': clientVersion},
      }),
      'initialize',
    );
    if (result['protocolVersion'] != mcpProtocolVersion) {
      throw McpProtocolError('server negotiated an unsupported protocol version');
    }
    await _notify('notifications/initialized');
  }

  /// Lists the tools the server offers through `tools/list`.
  ///
  /// Throws [McpProtocolError] when the result does not match the MCP schema.
  Future<List<McpTool>> listTools() async {
    final result = _asObject(await _request('tools/list', const <String, Object?>{}), 'tools/list');
    final tools = result['tools'];
    if (tools is! List<Object?>) {
      throw McpProtocolError('tools/list result has no tools array');
    }
    if (tools.length > maxToolsPerList) {
      throw McpProtocolError('tools/list returned more than $maxToolsPerList tools');
    }
    return List<McpTool>.unmodifiable(tools.map(_parseTool));
  }

  /// Calls the tool [name] with [arguments] through `tools/call`.
  ///
  /// Throws an [ArgumentError] when [name] is empty. The arguments must be JSON-encodable.
  Future<McpToolResult> callTool(String name, {Map<String, Object?> arguments = const <String, Object?>{}}) async {
    if (name.isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be empty');
    }
    final result = _asObject(
      await _request('tools/call', <String, Object?>{'name': name, 'arguments': arguments}),
      'tools/call',
    );
    final content = result['content'];
    if (content is! List<Object?>) {
      throw McpProtocolError('tools/call result has no content array');
    }
    if (content.length > maxContentItems) {
      throw McpProtocolError('tools/call returned more than $maxContentItems items');
    }
    return McpToolResult(
      content: List<McpContent>.unmodifiable(content.map(_parseContent)),
      isError: result['isError'] == true,
    );
  }

  /// Closes the client, fails pending requests and closes the transport. Idempotent.
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    _failAll(McpTransportClosedError(_clientClosedMessage));
    await _subscription.cancel();
    await _transport.close();
  }

  Future<Object?> _request(String method, Map<String, Object?> params) async {
    _ensureOpen();
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    completer.future.ignore();
    try {
      await _transport.send(
        jsonEncode(<String, Object?>{'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params}),
      );
    } on Object {
      _pending.remove(id);
      rethrow;
    }
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(id);
        throw McpTimeoutError('no answer to $method within ${timeout.inMilliseconds} ms');
      },
    );
  }

  Future<void> _notify(String method) async {
    _ensureOpen();
    await _transport.send(jsonEncode(<String, Object?>{'jsonrpc': '2.0', 'method': method}));
  }

  void _ensureOpen() {
    if (_closed || _transportDone) {
      throw McpTransportClosedError(_clientClosedMessage);
    }
  }

  void _onMessage(String raw) {
    final Map<String, Object?> message;
    try {
      message = _decodeObject(raw);
    } on McpError catch (error) {
      _failAll(error);
      return;
    }
    final id = message['id'];
    if (id is! int || !(message.containsKey('result') || message.containsKey('error'))) {
      // Notifications and server-initiated requests are not answers.
      return;
    }
    final completer = _pending.remove(id);
    if (completer == null) {
      // A late answer to a request that already timed out.
      return;
    }
    if (message.containsKey('error')) {
      completer.completeError(_errorFrom(message['error']));
    } else {
      completer.complete(message['result']);
    }
  }

  Map<String, Object?> _decodeObject(String raw) {
    if (raw.length > maxMessageLength) {
      throw McpProtocolError('message exceeds $maxMessageLength code units');
    }
    checkJsonDepth(raw);
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw McpProtocolError('message is not valid JSON');
    }
    if (decoded is! Map<String, Object?>) {
      throw McpProtocolError('message is not a JSON object');
    }
    return decoded;
  }

  McpError _errorFrom(Object? error) {
    final code = error is Map<String, Object?> ? error['code'] : null;
    final text = error is Map<String, Object?> ? error['message'] : null;
    if (code is int && text is String) {
      return JsonRpcError(code, text);
    }
    return McpProtocolError('JSON-RPC error object is malformed');
  }

  void _failAll(McpError error) {
    final waiting = _pending.values.toList();
    _pending.clear();
    for (final completer in waiting) {
      completer.completeError(error);
    }
  }

  void _onTransportError(Object error) {
    _failAll(error is McpError ? error : McpTransportError('transport failed'));
  }

  void _onTransportDone() {
    _transportDone = true;
    _failAll(McpTransportClosedError('transport closed before an answer arrived'));
  }

  Map<String, Object?> _asObject(Object? value, String method) {
    if (value is! Map<String, Object?>) {
      throw McpProtocolError('$method result is not a JSON object');
    }
    return value;
  }

  McpTool _parseTool(Object? item) {
    if (item is! Map<String, Object?>) {
      throw McpProtocolError('tool entry is not a JSON object');
    }
    final name = item['name'];
    if (name is! String || name.isEmpty) {
      throw McpProtocolError('tool entry has no name');
    }
    final description = item['description'];
    final schema = item['inputSchema'];
    return McpTool(
      name: name,
      description: description is String ? description : null,
      inputSchema: schema is Map<String, Object?> ? schema : const <String, Object?>{},
    );
  }

  McpContent _parseContent(Object? item) {
    if (item is! Map<String, Object?>) {
      throw McpProtocolError('content item is not a JSON object');
    }
    final type = item['type'];
    if (type is! String) {
      throw McpProtocolError('content item has no type');
    }
    final text = item['text'];
    return McpContent(type: type, text: text is String ? text : null);
  }
}
