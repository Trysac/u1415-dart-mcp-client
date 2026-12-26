// Sample MCP server over stdio, used by the client tests. It is not part of the library.
import 'dart:convert';
import 'dart:io';

void main() {
  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen(_handleLine);
}

void _handleLine(String line) {
  final message = jsonDecode(line) as Map<String, Object?>;
  final id = message['id'];
  final method = message['method'];
  if (id == null || method is! String) {
    return;
  }
  final params = message['params'] as Map<String, Object?>? ?? const <String, Object?>{};
  switch (method) {
    case 'initialize':
      _reply(id, <String, Object?>{
        'protocolVersion': '2024-11-05',
        'capabilities': <String, Object?>{'tools': <String, Object?>{}},
        'serverInfo': <String, Object?>{'name': 'sample-server', 'version': '0.1.0'},
      });
    case 'tools/list':
      _reply(id, <String, Object?>{
        'tools': <Object?>[
          <String, Object?>{
            'name': 'echo',
            'description': 'Echoes the text argument',
            'inputSchema': <String, Object?>{'type': 'object'},
          },
          <String, Object?>{'name': 'fail', 'description': 'Always reports a tool error'},
        ],
      });
    case 'tools/call':
      _callTool(id, params);
    default:
      _fail(id, -32601, 'Method not found');
  }
}

void _callTool(Object? id, Map<String, Object?> params) {
  final arguments = params['arguments'] as Map<String, Object?>? ?? const <String, Object?>{};
  switch (params['name']) {
    case 'echo':
      _reply(id, <String, Object?>{
        'content': <Object?>[
          <String, Object?>{'type': 'text', 'text': arguments['text']},
        ],
      });
    case 'fail':
      _reply(id, <String, Object?>{
        'content': <Object?>[
          <String, Object?>{'type': 'text', 'text': 'failed on purpose'},
        ],
        'isError': true,
      });
    case 'slow':
      return;
    case 'exit':
      exit(0);
    default:
      _fail(id, -32602, 'Unknown tool');
  }
}

void _reply(Object? id, Object? result) {
  stdout.writeln(jsonEncode(<String, Object?>{'jsonrpc': '2.0', 'id': id, 'result': result}));
}

void _fail(Object? id, int code, String message) {
  stdout.writeln(
    jsonEncode(<String, Object?>{
      'jsonrpc': '2.0',
      'id': id,
      'error': <String, Object?>{'code': code, 'message': message},
    }),
  );
}
