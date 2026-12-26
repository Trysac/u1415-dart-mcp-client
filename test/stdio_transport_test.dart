import 'dart:io';

import 'package:test/test.dart';
import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart';

const String _sampleServer = 'test/fixtures/sample_mcp_server.dart';

Future<StdioTransport> _startSample({int maxLineLength = defaultMaxMessageLength}) =>
    StdioTransport.start(Platform.resolvedExecutable, <String>[_sampleServer], maxLineLength: maxLineLength);

void main() {
  group('Initialize handshake and tools/list over a transport interface with HTTP and stdio implementations', () {
    test('handshake and tools/list work against the sample stdio server', () async {
      final client = McpClient(await _startSample());
      addTearDown(client.close);
      await client.initialize();
      final tools = await client.listTools();
      expect(tools.map((tool) => tool.name), <String>['echo', 'fail']);
    });
  });

  group('tools/call returns typed results; JSON-RPC errors, timeouts and closed transports map to distinct exceptions, each tested', () {
    test('tools/call returns the echoed text over stdio', () async {
      final client = McpClient(await _startSample());
      addTearDown(client.close);
      await client.initialize();
      final result = await client.callTool('echo', arguments: <String, Object?>{'text': 'hello over stdio'});
      expect(result.content.single.text, 'hello over stdio');
      expect(result.isError, isFalse);
    });

    test('tools/call reports a tool failure through isError', () async {
      final client = McpClient(await _startSample());
      addTearDown(client.close);
      await client.initialize();
      final result = await client.callTool('fail');
      expect(result.isError, isTrue);
      expect(result.content.single.text, 'failed on purpose');
    });

    test('an unknown tool maps to JsonRpcError', () async {
      final client = McpClient(await _startSample());
      addTearDown(client.close);
      await client.initialize();
      await expectLater(
        client.callTool('missing'),
        throwsA(isA<JsonRpcError>().having((error) => error.rpcCode, 'rpcCode', -32602)),
      );
    });

    test('a silent server maps to McpTimeoutError', () async {
      final client = McpClient(await _startSample(), timeout: const Duration(seconds: 5));
      addTearDown(client.close);
      await client.initialize();
      await expectLater(client.callTool('slow'), throwsA(isA<McpTimeoutError>()));
    });

    test('a server that exits maps to McpTransportClosedError', () async {
      final client = McpClient(await _startSample());
      addTearDown(client.close);
      await client.initialize();
      await expectLater(client.callTool('exit'), throwsA(isA<McpTransportClosedError>()));
    });
  });

  group('stdio transport safety', () {
    test('a missing executable raises McpTransportError', () async {
      await expectLater(
        StdioTransport.start('/nonexistent/dart-mcp-sample-server', <String>[]),
        throwsA(isA<McpTransportError>()),
      );
    });

    test('a maxLineLength below 1 is rejected', () async {
      await expectLater(
        StdioTransport.start(Platform.resolvedExecutable, <String>[_sampleServer], maxLineLength: 0),
        throwsArgumentError,
      );
    });

    test('an oversized server line fails the pending request with McpProtocolError', () async {
      final client = McpClient(await _startSample(maxLineLength: 16));
      addTearDown(client.close);
      await expectLater(client.initialize(), throwsA(isA<McpProtocolError>()));
    });

    test('a message containing a line break is rejected before writing', () async {
      final transport = await _startSample();
      addTearDown(transport.close);
      await expectLater(transport.send('{${String.fromCharCode(10)}}'), throwsA(isA<McpProtocolError>()));
    });

    test('sending after close raises McpTransportClosedError and close is idempotent', () async {
      final transport = await _startSample();
      await transport.close();
      await transport.close();
      await expectLater(transport.send('{}'), throwsA(isA<McpTransportClosedError>()));
    });
  });
}
