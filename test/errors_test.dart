import 'package:test/test.dart';
import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart';

void main() {
  group('McpError', () {
    test('every error type carries a stable machine-readable code', () {
      expect(JsonRpcError(-32601, 'Method not found').code, 'jsonrpc');
      expect(McpTimeoutError('slow').code, 'timeout');
      expect(McpTransportClosedError('closed').code, 'transport_closed');
      expect(McpTransportError('down').code, 'transport');
      expect(McpProtocolError('bad').code, 'protocol');
    });

    test('JsonRpcError keeps the numeric rpc code', () {
      final error = JsonRpcError(-32601, 'Method not found');
      expect(error.rpcCode, -32601);
      expect(error.message, 'Method not found');
    });

    test('messages longer than 200 characters are clipped', () {
      expect(McpProtocolError('x' * 250).message, 'x' * 200);
    });

    test('messages of 200 characters or fewer are kept unchanged', () {
      expect(McpProtocolError('x' * 200).message, 'x' * 200);
    });

    test('toString names the type and the code', () {
      expect(McpTimeoutError('slow').toString(), 'McpTimeoutError(timeout): slow');
    });

    test('every error is an Exception and an McpError', () {
      expect(McpTransportError('down'), isA<Exception>());
      expect(McpTransportError('down'), isA<McpError>());
    });
  });
}
