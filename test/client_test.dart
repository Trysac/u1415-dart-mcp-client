import 'dart:async';
import 'dart:convert';

import 'package:test/test.dart';
import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart';

typedef _Responder = Map<String, Object?>? Function(Map<String, Object?> request);

/// In-memory transport; the responder decides which answer, if any, each request gets.
final class FakeTransport implements McpTransport {
  FakeTransport([this._responder]);

  final _Responder? _responder;
  final StreamController<String> _incoming = StreamController<String>();
  final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
  McpError? sendError;
  bool closed = false;

  @override
  Stream<String> get incoming => _incoming.stream;

  @override
  Future<void> send(String message) async {
    final error = sendError;
    if (error != null) {
      throw error;
    }
    final request = jsonDecode(message) as Map<String, Object?>;
    sent.add(request);
    final reply = _responder?.call(request);
    if (reply != null) {
      _incoming.add(jsonEncode(reply));
    }
  }

  void inject(String raw) => _incoming.add(raw);

  void injectError(Object error) => _incoming.addError(error);

  Future<void> finish() => _incoming.close();

  @override
  Future<void> close() async {
    closed = true;
    if (!_incoming.isClosed) {
      await _incoming.close();
    }
  }
}

Map<String, Object?> _result(Map<String, Object?> request, Object? result) => <String, Object?>{
  'jsonrpc': '2.0',
  'id': request['id'],
  'result': result,
};

Map<String, Object?> _failure(Map<String, Object?> request, Object? error) => <String, Object?>{
  'jsonrpc': '2.0',
  'id': request['id'],
  'error': error,
};

/// Answers the handshake and the MCP methods with valid results; notifications get no answer.
Map<String, Object?>? _standard(Map<String, Object?> request) {
  if (request['id'] == null) {
    return null;
  }
  switch (request['method']) {
    case 'initialize':
      return _result(request, <String, Object?>{
        'protocolVersion': mcpProtocolVersion,
        'capabilities': <String, Object?>{},
      });
    case 'tools/list':
      return _result(request, <String, Object?>{
        'tools': <Object?>[
          <String, Object?>{
            'name': 'echo',
            'description': 'Echo',
            'inputSchema': <String, Object?>{'type': 'object'},
          },
        ],
      });
    case 'tools/call':
      return _result(request, <String, Object?>{
        'content': <Object?>[
          <String, Object?>{'type': 'text', 'text': 'pong'},
        ],
      });
    default:
      return _failure(request, <String, Object?>{'code': -32601, 'message': 'Method not found'});
  }
}

void main() {
  group('Initialize handshake and tools/list over a transport interface with HTTP and stdio implementations', () {
    test('initialize sends initialize then notifications/initialized', () async {
      final transport = FakeTransport(_standard);
      final client = McpClient(transport);
      addTearDown(client.close);
      await client.initialize();
      expect(transport.sent.map((message) => message['method']), <Object?>['initialize', 'notifications/initialized']);
      final params = transport.sent.first['params'] as Map<String, Object?>;
      expect(params['protocolVersion'], '2024-11-05');
      expect(params['clientInfo'], <String, Object?>{'name': 'dart-mcp-client', 'version': '0.1.0'});
    });

    test('initialize rejects a server that negotiates another protocol version', () async {
      final transport = FakeTransport(
        (request) => _result(request, <String, Object?>{'protocolVersion': '1999-01-01'}),
      );
      final client = McpClient(transport);
      addTearDown(client.close);
      await expectLater(client.initialize(), throwsA(isA<McpProtocolError>()));
    });

    test('initialize rejects a result that is not an object', () async {
      final transport = FakeTransport((request) => _result(request, 'nope'));
      final client = McpClient(transport);
      addTearDown(client.close);
      await expectLater(client.initialize(), throwsA(isA<McpProtocolError>()));
    });

    test('listTools returns the tools with their description and schema', () async {
      final client = McpClient(FakeTransport(_standard));
      addTearDown(client.close);
      final tools = await client.listTools();
      expect(tools.single.name, 'echo');
      expect(tools.single.description, 'Echo');
      expect(tools.single.inputSchema, <String, Object?>{'type': 'object'});
    });

    test('listTools fills in missing description and schema', () async {
      final transport = FakeTransport(
        (request) => _result(request, <String, Object?>{
          'tools': <Object?>[
            <String, Object?>{'name': 'bare', 'description': 7},
          ],
        }),
      );
      final client = McpClient(transport);
      addTearDown(client.close);
      final tool = (await client.listTools()).single;
      expect(tool.description, isNull);
      expect(tool.inputSchema, isEmpty);
    });

    test('listTools rejects results that break the tools schema', () async {
      final bad = <Object?>[
        <String, Object?>{'tools': 'x'},
        <String, Object?>{
          'tools': <Object?>['x'],
        },
        <String, Object?>{
          'tools': <Object?>[
            <String, Object?>{'name': ''},
          ],
        },
        <String, Object?>{
          'tools': <Object?>[
            <String, Object?>{'name': 3},
          ],
        },
        <Object?>[],
      ];
      for (final result in bad) {
        final client = McpClient(FakeTransport((request) => _result(request, result)));
        addTearDown(client.close);
        await expectLater(client.listTools(), throwsA(isA<McpProtocolError>()));
      }
    });

    test('listTools rejects more than maxToolsPerList tools', () async {
      final many = <Object?>[
        for (var i = 0; i <= maxToolsPerList; i++) <String, Object?>{'name': 'tool$i'},
      ];
      final client = McpClient(FakeTransport((request) => _result(request, <String, Object?>{'tools': many})));
      addTearDown(client.close);
      await expectLater(client.listTools(), throwsA(isA<McpProtocolError>()));
    });
  });

  group('tools/call returns typed results; JSON-RPC errors, timeouts and closed transports map to distinct exceptions, each tested', () {
    test('callTool sends the name and arguments and returns typed content', () async {
      final transport = FakeTransport(
        (request) => _result(request, <String, Object?>{
          'content': <Object?>[
            <String, Object?>{'type': 'text', 'text': 'hello'},
          ],
          'isError': true,
        }),
      );
      final client = McpClient(transport);
      addTearDown(client.close);
      final result = await client.callTool('echo', arguments: <String, Object?>{'text': 'hello'});
      expect(result.content.single.type, 'text');
      expect(result.content.single.text, 'hello');
      expect(result.isError, isTrue);
      final params = transport.sent.single['params'] as Map<String, Object?>;
      expect(params, <String, Object?>{
        'name': 'echo',
        'arguments': <String, Object?>{'text': 'hello'},
      });
    });

    test('callTool leaves text null for non-text items and isError false by default', () async {
      final transport = FakeTransport(
        (request) => _result(request, <String, Object?>{
          'content': <Object?>[
            <String, Object?>{'type': 'image'},
          ],
        }),
      );
      final client = McpClient(transport);
      addTearDown(client.close);
      final result = await client.callTool('picture');
      expect(result.content.single.text, isNull);
      expect(result.isError, isFalse);
    });

    test('callTool rejects an empty tool name', () async {
      final client = McpClient(FakeTransport(_standard));
      addTearDown(client.close);
      await expectLater(client.callTool(''), throwsArgumentError);
    });

    test('callTool rejects results that break the content schema', () async {
      final bad = <Object?>[
        <String, Object?>{'x': 1},
        <String, Object?>{'content': 'text'},
        <String, Object?>{
          'content': <Object?>[1],
        },
        <String, Object?>{
          'content': <Object?>[
            <String, Object?>{'text': 'x'},
          ],
        },
        'not an object',
      ];
      for (final result in bad) {
        final client = McpClient(FakeTransport((request) => _result(request, result)));
        addTearDown(client.close);
        await expectLater(client.callTool('echo'), throwsA(isA<McpProtocolError>()));
      }
    });

    test('callTool rejects more than maxContentItems items', () async {
      final items = <Object?>[
        for (var i = 0; i <= maxContentItems; i++) <String, Object?>{'type': 'text', 'text': 'x'},
      ];
      final client = McpClient(FakeTransport((request) => _result(request, <String, Object?>{'content': items})));
      addTearDown(client.close);
      await expectLater(client.callTool('echo'), throwsA(isA<McpProtocolError>()));
    });

    test('a JSON-RPC error object maps to JsonRpcError with the rpc code', () async {
      final client = McpClient(FakeTransport(_standard));
      addTearDown(client.close);
      await client.initialize();
      await expectLater(
        McpClient(
          FakeTransport(
            (request) => _failure(request, <String, Object?>{'code': -32601, 'message': 'Method not found'}),
          ),
        ).listTools(),
        throwsA(
          isA<JsonRpcError>()
              .having((error) => error.rpcCode, 'rpcCode', -32601)
              .having((error) => error.code, 'code', 'jsonrpc'),
        ),
      );
    });

    test('malformed JSON-RPC error objects map to McpProtocolError', () async {
      final bad = <Object?>[
        'boom',
        <String, Object?>{'code': 'x', 'message': 'y'},
        <String, Object?>{'code': 1},
      ];
      for (final error in bad) {
        final client = McpClient(FakeTransport((request) => _failure(request, error)));
        addTearDown(client.close);
        await expectLater(client.listTools(), throwsA(isA<McpProtocolError>()));
      }
    });

    test('a silent server maps to McpTimeoutError naming the method', () async {
      final client = McpClient(FakeTransport(), timeout: const Duration(milliseconds: 20));
      addTearDown(client.close);
      await expectLater(
        client.listTools(),
        throwsA(isA<McpTimeoutError>().having((error) => error.message, 'message', contains('tools/list'))),
      );
    });

    test('a late answer after a timeout is ignored', () async {
      final transport = FakeTransport((request) => request['method'] == 'tools/list' ? null : _standard(request));
      final client = McpClient(transport, timeout: const Duration(milliseconds: 20));
      addTearDown(client.close);
      await expectLater(client.listTools(), throwsA(isA<McpTimeoutError>()));
      transport.inject(jsonEncode(_result(transport.sent.first, <String, Object?>{'tools': <Object?>[]})));
      final result = await client.callTool('echo');
      expect(result.content.single.text, 'pong');
    });

    test('a transport that closes with a request pending maps to McpTransportClosedError', () async {
      final transport = FakeTransport();
      final client = McpClient(transport);
      addTearDown(client.close);
      final check = expectLater(client.listTools(), throwsA(isA<McpTransportClosedError>()));
      await transport.finish();
      await check;
      await expectLater(client.listTools(), throwsA(isA<McpTransportClosedError>()));
    });

    test('a send failure propagates to the caller', () async {
      final transport = FakeTransport(_standard)..sendError = McpTransportError('down');
      final client = McpClient(transport);
      addTearDown(client.close);
      await expectLater(client.listTools(), throwsA(isA<McpTransportError>()));
    });

    test('close fails pending requests, closes the transport and is idempotent', () async {
      final transport = FakeTransport();
      final client = McpClient(transport);
      final check = expectLater(client.listTools(), throwsA(isA<McpTransportClosedError>()));
      await client.close();
      await client.close();
      await check;
      expect(transport.closed, isTrue);
      await expectLater(client.listTools(), throwsA(isA<McpTransportClosedError>()));
    });

    test('an McpError from the transport is passed through unchanged', () async {
      final transport = FakeTransport();
      final client = McpClient(transport);
      addTearDown(client.close);
      final check = expectLater(client.listTools(), throwsA(isA<McpTransportError>()));
      transport.injectError(McpTransportError('reset'));
      await check;
    });

    test('any other transport error is wrapped in McpTransportError', () async {
      final transport = FakeTransport();
      final client = McpClient(transport);
      addTearDown(client.close);
      final check = expectLater(
        client.listTools(),
        throwsA(isA<McpTransportError>().having((error) => error.message, 'message', 'transport failed')),
      );
      transport.injectError(StateError('unexpected'));
      await check;
    });
  });

  group('incoming message limits and tolerance', () {
    test('invalid JSON and non-object JSON fail the pending request', () async {
      for (final raw in <String>['not json', '[1]']) {
        final transport = FakeTransport();
        final client = McpClient(transport);
        addTearDown(client.close);
        final check = expectLater(client.listTools(), throwsA(isA<McpProtocolError>()));
        transport.inject(raw);
        await check;
      }
    });

    test('a message longer than maxMessageLength fails the pending request', () async {
      final transport = FakeTransport();
      final client = McpClient(transport, maxMessageLength: 50);
      addTearDown(client.close);
      final check = expectLater(client.listTools(), throwsA(isA<McpProtocolError>()));
      transport.inject(jsonEncode(<String, Object?>{'jsonrpc': '2.0', 'id': 1, 'result': 'x' * 100}));
      await check;
    });

    test('a maxMessageLength below 1 is rejected', () {
      expect(() => McpClient(FakeTransport(), maxMessageLength: 0), throwsArgumentError);
    });

    test('nesting deeper than the JSON depth limit fails the pending request', () async {
      final transport = FakeTransport();
      final client = McpClient(transport);
      addTearDown(client.close);
      final check = expectLater(
        client.listTools(),
        throwsA(isA<McpProtocolError>().having((error) => error.message, 'message', contains('nesting'))),
      );
      transport.inject('[' * 65 + ']' * 65);
      await check;
    });

    test('notifications from the server are ignored while a request is pending', () async {
      final transport = FakeTransport((request) => request['method'] == 'tools/list' ? null : _standard(request));
      final client = McpClient(transport);
      addTearDown(client.close);
      final pending = client.listTools();
      transport.inject(jsonEncode(<String, Object?>{'jsonrpc': '2.0', 'method': 'notifications/tools/list_changed'}));
      transport.inject(jsonEncode(_result(transport.sent.single, <String, Object?>{'tools': <Object?>[]})));
      expect(await pending, isEmpty);
    });
  });
}
