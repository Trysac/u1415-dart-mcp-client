/// Maximum number of characters kept from any error message.
const int _maxErrorMessageLength = 200;

String _clip(String message) =>
    message.length <= _maxErrorMessageLength ? message : message.substring(0, _maxErrorMessageLength);

/// Base class of every error raised by this library.
///
/// Each subclass has a stable, machine-readable [code]. Messages are clipped to
/// 200 characters and never contain request payloads or credentials.
abstract base class McpError implements Exception {
  /// Creates an error with a stable [code] and a clipped [message].
  McpError(this.code, String message) : message = _clip(message);

  /// Stable machine-readable code, for example `timeout`.
  final String code;

  /// Human-readable description, at most 200 characters.
  final String message;

  @override
  String toString() => '$runtimeType($code): $message';
}

/// The server answered a request with a JSON-RPC error object.
final class JsonRpcError extends McpError {
  /// Creates a JSON-RPC error carrying the numeric [rpcCode] of the server.
  JsonRpcError(this.rpcCode, String message) : super('jsonrpc', message);

  /// The JSON-RPC error code, for example -32601 for an unknown method.
  final int rpcCode;
}

/// No answer arrived within the client timeout.
final class McpTimeoutError extends McpError {
  /// Creates a timeout error.
  McpTimeoutError(String message) : super('timeout', message);
}

/// The transport was closed, or the server process exited, before an answer arrived.
final class McpTransportClosedError extends McpError {
  /// Creates a closed-transport error.
  McpTransportClosedError(String message) : super('transport_closed', message);
}

/// The transport failed, for example on a refused connection or an HTTP error status.
final class McpTransportError extends McpError {
  /// Creates a transport failure.
  McpTransportError(String message) : super('transport', message);
}

/// The peer sent a message that breaks the MCP or JSON-RPC rules, or exceeds a size limit.
final class McpProtocolError extends McpError {
  /// Creates a protocol violation error.
  McpProtocolError(String message) : super('protocol', message);
}
