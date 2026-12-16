/// A tool advertised by an MCP server through `tools/list`.
final class McpTool {
  /// Creates a tool description.
  const McpTool({required this.name, this.description, this.inputSchema = const <String, Object?>{}});

  /// Unique tool name used by `tools/call`.
  final String name;

  /// Optional human-readable description.
  final String? description;

  /// JSON Schema of the arguments, as sent by the server.
  final Map<String, Object?> inputSchema;
}

/// One content item of a `tools/call` result.
final class McpContent {
  /// Creates a content item of the given [type].
  const McpContent({required this.type, this.text});

  /// Content type reported by the server, for example `text`.
  final String type;

  /// Text of a text item, or null for other content types.
  final String? text;
}

/// The typed result of a `tools/call` request.
final class McpToolResult {
  /// Creates a tool result.
  const McpToolResult({required this.content, this.isError = false});

  /// Content items returned by the tool.
  final List<McpContent> content;

  /// True when the tool reports a failure in its result.
  final bool isError;
}
