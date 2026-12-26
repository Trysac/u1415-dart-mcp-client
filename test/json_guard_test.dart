import 'package:test/test.dart';
import 'package:trysac_dart_mcp_client/src/json_guard.dart';
import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart';

void main() {
  final bs = String.fromCharCode(92);

  group('checkJsonDepth', () {
    test('accepts nesting up to the limit', () {
      expect(() => checkJsonDepth('[[1]]', maxDepth: 2), returnsNormally);
    });

    test('rejects nesting beyond the limit with McpProtocolError', () {
      expect(() => checkJsonDepth('[[[1]]]', maxDepth: 2), throwsA(isA<McpProtocolError>()));
    });

    test('uses 64 levels by default', () {
      final deep = '[' * 64 + ']' * 64;
      expect(() => checkJsonDepth(deep), returnsNormally);
      expect(() => checkJsonDepth('[' * 65 + ']' * 65), throwsA(isA<McpProtocolError>()));
    });

    test('ignores brackets inside strings, including escaped quotes', () {
      final text = '{"a":"[[[[[[","b":"$bs"]]]"}';
      expect(() => checkJsonDepth(text, maxDepth: 1), returnsNormally);
    });

    test('an escaped backslash ends the string', () {
      final text = '["$bs$bs"]';
      expect(() => checkJsonDepth(text, maxDepth: 1), returnsNormally);
    });
  });
}
