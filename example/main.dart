// Example: list the tools of the sample server and call `echo`.
// In a Flutter app, run the same calls from a widget's State (for example in initState).
// Run from the repository root: dart run example/main.dart
import 'dart:io';

import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart';

Future<void> main() async {
  final transport = await StdioTransport.start(Platform.resolvedExecutable, <String>[
    'test/fixtures/sample_mcp_server.dart',
  ]);
  final client = McpClient(transport);
  try {
    await client.initialize();
    for (final tool in await client.listTools()) {
      stdout.writeln('tool: ${tool.name}');
    }
    final result = await client.callTool('echo', arguments: <String, Object?>{'text': 'hello'});
    stdout.writeln(result.content.first.text);
  } on McpError catch (error) {
    stdout.writeln('MCP error: $error');
  } finally {
    await client.close();
  }
}
