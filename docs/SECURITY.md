# Security notes

## Threat model

The package is a client library. It opens network connections (HTTP) and starts child processes (stdio) on behalf of the caller. The MCP server is treated as untrusted input.

### Defended

- **Oversized messages**: each incoming message is limited to 1 MiB by default (`maxMessageLength` for HTTP and stdio `maxLineLength`). HTTP response bodies are limited by `maxResponseBytes`. A message above the limit fails the pending request with `McpProtocolError`.
- **Deep nesting**: incoming JSON deeper than 64 levels fails with `McpProtocolError` before decoding.
- **Oversized results**: more than 1000 tools or more than 1000 content items fails with `McpProtocolError`.
- **Malformed responses**: invalid JSON, non-object messages, malformed schemas and malformed error objects fail with `McpProtocolError`. A server that negotiates another protocol version is rejected.
- **Line injection over stdio**: a message that contains a line break is rejected before it is written to the child process.
- **Hanging servers**: a request without an answer fails with `McpTimeoutError` after the `timeout` option. Late answers are ignored.
- **Error text**: error messages are clipped to 200 characters. A non-HTTP URI is rejected without echoing the URI, so credentials in it are not repeated in the error.
- **Invalid caller input**: an empty tool name and non-positive limits are rejected with `ArgumentError`.

### Not defended

- **Server trust**: the client does not authenticate the server. It has no TLS configuration option and no authentication or header option for HTTP.
- **Tool effects**: the client does not check what a tool does. Callers must decide which tools to call and what arguments to send.
- **Child process**: `StdioTransport.start` runs the executable and arguments given by the caller. The caller is responsible for their origin.
- **Streaming and sessions**: server-sent event streams and session identifiers are not implemented, so such features are not protected.
- **Resource use**: the limits bound message size and count, but the package does not limit the number of concurrent requests or the total time spent on a connection beyond the per-request timeout.

### Supply chain

The package has no runtime dependencies outside the Dart SDK. The repository commits `pubspec.lock`, and CI and local gates are described in the factory configuration.

## Publishing

The package is not published to pub.dev. Releases are git tags.

To report a vulnerability, see [SECURITY.md](../SECURITY.md).
