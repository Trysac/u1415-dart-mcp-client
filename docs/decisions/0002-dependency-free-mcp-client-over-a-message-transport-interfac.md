# Dependency-free MCP client over a message transport interface

Status: accepted (generated, pending human review)

## Context

Flutter apps need a small MCP client that talks to servers over HTTP or stdio, lists tools, calls them and reports protocol and transport errors clearly. Allowed dependencies are empty, so the client must rely on dart:io and dart:convert only.

## Decision

The client is built on an McpTransport interface that carries one JSON-RPC message per string. McpClient owns request ids, pending completers, the handshake and the typed result parsing. HttpTransport posts each message and StdioTransport writes one line per message to a child process. Every failure maps to one class under the base McpError with a stable code: JsonRpcError, McpTimeoutError, McpTransportClosedError, McpTransportError and McpProtocolError. Incoming messages are bounded by length and JSON nesting depth before decoding.

## Consequences

Any transport with a message stream can be plugged in, and tests run with an in-memory fake, a local HTTP server and a bundled sample stdio server without network access. The HTTP transport supports plain JSON responses only, so server-sent event streams and session identifiers are not supported yet. Timeouts use real timers, so timing-sensitive tests keep generous margins.
