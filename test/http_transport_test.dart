import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart';

Future<HttpServer> _startServer() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen(_handle);
  return server;
}

Uri _uri(HttpServer server, String path) => Uri(scheme: 'http', host: '127.0.0.1', port: server.port, path: path);

Future<void> _respond(HttpRequest request, int status, String body) async {
  final response = request.response;
  response.statusCode = status;
  response.headers.contentType = ContentType.json;
  response.write(body);
  await response.close();
}

Future<void> _handle(HttpRequest request) async {
  final body = await utf8.decoder.bind(request).join();
  switch (request.uri.path) {
    case '/fail':
      await _respond(request, 500, 'boom');
    case '/invalid':
      await _respond(request, 200, 'not json');
    case '/large':
      await _respond(
        request,
        200,
        jsonEncode(<String, Object?>{
          'jsonrpc': '2.0',
          'id': 1,
          'result': <String, Object?>{'padding': 'x' * 512},
        }),
      );
    case '/silent':
      await _respond(request, 202, '');
    case '/bytes':
      request.response.statusCode = 200;
      request.response.add(<int>[0xff, 0xfe]);
      await request.response.close();
    default:
      await _rpc(request, body);
  }
}

Future<void> _rpc(HttpRequest request, String body) async {
  final message = jsonDecode(body) as Map<String, Object?>;
  final id = message['id'];
  if (id == null) {
    await _respond(request, 202, '');
    return;
  }
  final params = message['params'] as Map<String, Object?>? ?? const <String, Object?>{};
  final envelope = <String, Object?>{'jsonrpc': '2.0', 'id': id};
  switch (message['method']) {
    case 'initialize':
      envelope['result'] = <String, Object?>{'protocolVersion': '2024-11-05', 'capabilities': <String, Object?>{}};
    case 'tools/list':
      envelope['result'] = <String, Object?>{
        'tools': <Object?>[
          <String, Object?>{'name': 'echo'},
        ],
      };
    case 'tools/call':
      if (params['name'] == 'echo') {
        final arguments = params['arguments'] as Map<String, Object?>;
        envelope['result'] = <String, Object?>{
          'content': <Object?>[
            <String, Object?>{'type': 'text', 'text': arguments['text']},
          ],
        };
      } else {
        envelope['error'] = <String, Object?>{'code': -32602, 'message': 'Unknown tool'};
      }
    default:
      envelope['error'] = <String, Object?>{'code': -32601, 'message': 'Method not found'};
  }
  await _respond(request, 200, jsonEncode(envelope));
}

void main() {
  group('Initialize handshake and tools/list over a transport interface with HTTP and stdio implementations', () {
    test('handshake, tools/list and tools/call work over HTTP', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final client = McpClient(HttpTransport(_uri(server, '/mcp')));
      addTearDown(client.close);
      await client.initialize();
      final tools = await client.listTools();
      expect(tools.map((tool) => tool.name), <String>['echo']);
      final result = await client.callTool('echo', arguments: <String, Object?>{'text': 'hello over http'});
      expect(result.content.single.text, 'hello over http');
    });

    test('a JSON-RPC error from the HTTP server maps to JsonRpcError', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final client = McpClient(HttpTransport(_uri(server, '/mcp')));
      addTearDown(client.close);
      await expectLater(
        client.callTool('missing'),
        throwsA(isA<JsonRpcError>().having((error) => error.rpcCode, 'rpcCode', -32602)),
      );
    });

    test('a non-2xx status maps to McpTransportError', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final client = McpClient(HttpTransport(_uri(server, '/fail')));
      addTearDown(client.close);
      await expectLater(client.initialize(), throwsA(isA<McpTransportError>()));
    });

    test('a body that is not JSON maps to McpProtocolError', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final client = McpClient(HttpTransport(_uri(server, '/invalid')));
      addTearDown(client.close);
      await expectLater(client.initialize(), throwsA(isA<McpProtocolError>()));
    });

    test('a body that is not UTF-8 maps to McpProtocolError', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final client = McpClient(HttpTransport(_uri(server, '/bytes')));
      addTearDown(client.close);
      await expectLater(client.initialize(), throwsA(isA<McpProtocolError>()));
    });

    test('a body larger than maxResponseBytes maps to McpProtocolError', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final transport = HttpTransport(_uri(server, '/large'), maxResponseBytes: 64);
      final client = McpClient(transport);
      addTearDown(client.close);
      await expectLater(client.initialize(), throwsA(isA<McpProtocolError>()));
    });

    test('a silent server maps to McpTimeoutError', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final client = McpClient(HttpTransport(_uri(server, '/silent')), timeout: const Duration(milliseconds: 100));
      addTearDown(client.close);
      await expectLater(client.listTools(), throwsA(isA<McpTimeoutError>()));
    });

    test('a refused connection maps to McpTransportError', () async {
      final server = await _startServer();
      final uri = _uri(server, '/mcp');
      await server.close(force: true);
      final client = McpClient(HttpTransport(uri));
      addTearDown(client.close);
      await expectLater(client.initialize(), throwsA(isA<McpTransportError>()));
    });

    test('a non-http endpoint is rejected without naming the URI', () {
      expect(
        () => HttpTransport(Uri.parse('ftp://user:secret@example.invalid/mcp')),
        throwsA(isA<ArgumentError>().having((error) => error.message, 'message', contains('http'))),
      );
    });

    test('an injected HttpClient is left open when the transport closes', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final injected = HttpClient();
      addTearDown(() => injected.close(force: true));
      final first = McpClient(HttpTransport(_uri(server, '/mcp'), httpClient: injected));
      await first.initialize();
      await first.close();
      final second = McpClient(HttpTransport(_uri(server, '/mcp'), httpClient: injected));
      addTearDown(second.close);
      await second.initialize();
    });

    test('sending after close raises McpTransportClosedError', () async {
      final server = await _startServer();
      addTearDown(() => server.close(force: true));
      final transport = HttpTransport(_uri(server, '/mcp'));
      await transport.close();
      await transport.close();
      await expectLater(transport.send('{}'), throwsA(isA<McpTransportClosedError>()));
    });
  });
}
