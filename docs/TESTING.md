# Testing

## Running

```sh
dart test                    # all tests in test/
dart analyze                 # static analysis
```

## Test files

- `test/client_test.dart`: `McpClient` against an in-memory `FakeTransport` with scripted responses. Covers the `initialize` handshake and its protocol-version check, `listTools` and `callTool` result shapes and their rejection, the limits `maxToolsPerList` and `maxContentItems`, the mapping of JSON-RPC error objects to `JsonRpcError` and malformed ones to `McpProtocolError`, timeouts (`McpTimeoutError` naming the method, late answers ignored), transport closure (`McpTransportClosedError`), send failures, `close` idempotence, pass-through of `McpError` and wrapping of other transport errors in `McpTransportError`, invalid and oversized incoming messages, nesting limits, and ignored server notifications.
- `test/errors_test.dart`: the `McpError` family. Covers the stable codes (`jsonrpc`, `timeout`, `transport_closed`, `transport`, `protocol`), `JsonRpcError.rpcCode`, the 200-character clipping of messages, `toString`, and the inheritance from `Exception` and `McpError`.
- `test/http_transport_test.dart`: `HttpTransport` against a local `dart:io` HTTP server started in the test. Covers a full handshake, `tools/list` and `tools/call` over HTTP, JSON-RPC errors, non-2xx statuses, bodies that are not JSON or not UTF-8, the `maxResponseBytes` limit, silent servers, refused connections, rejection of non-HTTP URIs without echoing the URI, leaving an injected `HttpClient` open on close, and sending after close.
- `test/stdio_transport_test.dart`: `StdioTransport` against the bundled sample server `test/fixtures/sample_mcp_server.dart`. Covers the handshake and `tools/list`, `tools/call` success and tool-level failure (`isError`), unknown tools, a silent server (timeout), a server that exits (`McpTransportClosedError`), a missing executable, `maxLineLength` validation, oversized lines, rejection of messages that contain a line break, and sending after close.
- `test/json_guard_test.dart`: `checkJsonDepth` from `lib/src/json_guard.dart`. Covers the default limit of 64, custom limits, brackets inside strings, and escaped backslashes.
- `test/fixtures/sample_mcp_server.dart`: a sample stdio MCP server used by the tests. It is not part of the library.
- `test/text_test.dart` and `test/text_properties_test.dart`: empty placeholders (`void main() {}`) with no tests.

## Policy

- Tests exercise the public API through `package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart`, and they assert returned values, thrown error types and error messages.
- The tests are example-based. No property tests exist yet.
- The tests are deterministic and need no network access beyond the loopback interface. They do not call a live model or a remote service.
- The HTTP and stdio tests start their own servers and processes and clean them up with `addTearDown`.

## Layout

Tests live in `test/`. The sample stdio server is in `test/fixtures/`. Tests read fixtures with paths relative to the package root, where `dart test` runs.
