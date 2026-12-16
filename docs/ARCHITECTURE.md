# Architecture

## Purpose

The Dart package `trysac_dart_mcp_client` is a dependency-free MCP client. It connects to a Model Context Protocol server over HTTP POST or over a child process's stdio, performs the `initialize` handshake, lists tools with `tools/list`, calls them with `tools/call`, and reports failures as a typed error family.

## Shape

```text
caller code --> import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart'
                    |
                    +-- McpClient (request/response correlation, timeouts, handshake, validation)
                          |
                          +-- McpTransport (interface: incoming, send, close)
                                +-- HttpTransport (one JSON POST per message)
                                +-- StdioTransport (newline-delimited JSON over a child process)
                          +-- json_guard (checkJsonDepth: rejects nesting above 64 levels)
                          +-- McpError family (JsonRpcError, McpTimeoutError, McpTransportClosedError,
                              McpTransportError, McpProtocolError)
```

- **Public API**: the declarations exported by `lib/trysac_dart_mcp_client.dart`. The file `lib/src/json_guard.dart` is internal.
- **Client**: `McpClient` sends requests, matches each answer to its request by `id`, and ignores server notifications and answers that arrive after a timeout.
- **Transports**: `McpTransport` is the seam. The fake transport in the tests implements it in memory. `HttpTransport` and `StdioTransport` are the two shipped implementations.
- **Validation**: every incoming message is size-checked and depth-checked before decoding. Results are checked against the MCP shapes for `initialize`, `tools/list` and `tools/call`.
- **Errors**: the client maps failures to the `McpError` subclasses. Invalid caller input (an empty tool name, a non-positive limit, a non-HTTP URI) throws `ArgumentError`.

## Quality contract

The quality gates are described in [TESTING.md](TESTING.md). Security considerations are in [SECURITY.md](SECURITY.md).
