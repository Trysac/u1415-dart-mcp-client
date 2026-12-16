# dart-mcp-client

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/Trysac/u1415-dart-mcp-client/actions/workflows/ci.yml/badge.svg)](https://github.com/Trysac/u1415-dart-mcp-client/actions/workflows/ci.yml)

Minimal MCP client in Dart for Flutter apps: tool discovery, calls, HTTP and stdio transports and error handling

## Problem

Flutter apps that want to use MCP servers have no small client. This package connects to an MCP server over HTTP or stdio, lists its tools, calls them and reports protocol and transport errors clearly.

## Install

The package is not published to pub.dev. Depend on a release tag in `pubspec.yaml`:

```yaml
dependencies:
  trysac_dart_mcp_client:
    git:
      url: https://github.com/Trysac/u1415-dart-mcp-client.git
      ref: v0.1.0
```

Requires Dart 3.14 or newer. No dependencies outside the Dart SDK.

## Usage

```dart
import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart';

Future<void> main() async {
  final transport = await StdioTransport.start('dart', ['run', 'server.dart']);
  final client = McpClient(transport);
  await client.initialize();
  final tools = await client.listTools();
  final result = await client.callTool(tools.first.name, arguments: {'text': 'hi'});
  print(result.content.first.text);
  await client.close();
}
```

Use `HttpTransport(uri)` instead of `StdioTransport.start` for a server reachable over HTTP POST.

## Public API

- `McpClient(transport, {timeout, maxMessageLength})`: `maxMessageLength` below 1 throws `ArgumentError`.
- `initialize()`: sends `initialize` with protocol `2024-11-05` and client info `dart-mcp-client` 0.1.0, then `notifications/initialized`. A server that negotiates another protocol version, or a non-object result, throws `McpProtocolError`.
- `listTools()`: returns `List<McpTool>` with `name`, `description` (null when absent or not a string) and `inputSchema` (empty map when absent). More than 1000 tools throws `McpProtocolError`.
- `callTool(name, {arguments})`: returns a result with `content` (items with `type` and `text`, where `text` is null for non-text items) and `isError` (false by default). An empty name throws `ArgumentError`. More than 1000 content items throws `McpProtocolError`.
- `close()`: fails pending requests with `McpTransportClosedError`, closes the transport and is idempotent.
- `McpTransport`: interface with `incoming`, `send(message)` and `close()`.
- `HttpTransport(uri, {httpClient, maxResponseBytes})`: plain JSON request/response over POST only. It has no server-sent event streams and no session identifiers. A non-HTTP URI throws `ArgumentError`. An injected `HttpClient` stays open when the transport closes.
- `StdioTransport.start(executable, arguments, {maxLineLength})`: newline-delimited JSON with a child process. A message that contains a line break is rejected with `McpProtocolError` before it is written.

Errors (all extend `McpError`, which implements `Exception`):

| Type | Code | Raised when |
|---|---|---|
| `JsonRpcError` | `jsonrpc` | The server returns a JSON-RPC error object; `rpcCode` holds the numeric code. |
| `McpTimeoutError` | `timeout` | No answer arrives within `timeout`; the message names the method. |
| `McpTransportClosedError` | `transport_closed` | The transport is closed while a request is pending, or after close. |
| `McpTransportError` | `transport` | Send or connection failures, a non-2xx HTTP status, or a process that cannot start. |
| `McpProtocolError` | `protocol` | Invalid JSON, a non-object message, a malformed schema or error object, an unexpected protocol version, or an oversized or too deeply nested message. |

Error messages are clipped to 200 characters. `toString()` has the form `McpTimeoutError(timeout): slow`.

## Limits

- 1 MiB (`defaultMaxMessageLength`) per incoming message, adjustable with `maxMessageLength` or `maxLineLength`.
- 1000 tools per `tools/list` result and 1000 content items per `tools/call` result.
- 64 levels of JSON nesting per incoming message.
- Error messages are clipped to 200 characters.

For the threat model and the limits of what is defended, see [docs/SECURITY.md](docs/SECURITY.md).

## How to verify

```sh
dart pub get
dart analyze
dart test
```

The tests use a bundled sample stdio server and a local HTTP server on the loopback interface. They need no network access and no live model or remote service.

## Documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Testing](docs/TESTING.md) and [security](docs/SECURITY.md)
- [Project record](docs/PROJECT.md) and [stack](docs/STACK.md)

## License

[MIT](LICENSE) (c) 2026 Miguel Gomez
