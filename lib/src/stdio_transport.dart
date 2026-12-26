import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'client.dart' show defaultMaxMessageLength;
import 'errors.dart';
import 'transport.dart';

/// How long a server process may take to exit after its stdin is closed.
const Duration _exitGrace = Duration(seconds: 5);

/// An [McpTransport] that talks to a child process: one JSON message per line on stdin and stdout.
///
/// Lines longer than [maxLineLength] fail pending requests with [McpProtocolError].
/// Standard error is drained and discarded so that it cannot block the server.
final class StdioTransport implements McpTransport {
  StdioTransport._(this._process, this.maxLineLength) : _controller = StreamController<String>() {
    _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_onLine, onError: _onStreamError, onDone: _onDone);
    _process.stderr.listen((chunk) {}, onError: (Object error) {});
  }

  final Process _process;
  final StreamController<String> _controller;

  /// Upper bound for one line read from the server, in UTF-16 code units.
  final int maxLineLength;

  bool _closed = false;

  /// Starts [executable] with [arguments] and connects to its stdio.
  ///
  /// Throws an [ArgumentError] when [maxLineLength] is smaller than 1, and an
  /// [McpTransportError] when the process cannot be started.
  static Future<StdioTransport> start(
    String executable,
    List<String> arguments, {
    int maxLineLength = defaultMaxMessageLength,
  }) async {
    if (maxLineLength < 1) {
      throw ArgumentError.value(maxLineLength, 'maxLineLength', 'must be at least 1');
    }
    final Process process;
    try {
      process = await Process.start(executable, arguments);
    } on ProcessException {
      throw McpTransportError('could not start the server process');
    }
    return StdioTransport._(process, maxLineLength);
  }

  @override
  Stream<String> get incoming => _controller.stream;

  @override
  Future<void> send(String message) async {
    if (_closed) {
      throw McpTransportClosedError('stdio transport is closed');
    }
    if (message.codeUnits.any((unit) => unit == 10 || unit == 13)) {
      throw McpProtocolError('message must not contain line breaks');
    }
    try {
      _process.stdin.writeln(message);
      await _process.stdin.flush();
    } on Object {
      throw McpTransportClosedError('server process is not accepting input');
    }
  }

  @override
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    await _process.stdin.close().catchError((Object error) {});
    await _process.exitCode.timeout(
      _exitGrace,
      onTimeout: () {
        _process.kill();
        return -1;
      },
    );
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  void _onLine(String line) {
    if (_controller.isClosed || line.trim().isEmpty) {
      return;
    }
    if (line.length > maxLineLength) {
      _controller.addError(McpProtocolError('server line exceeds $maxLineLength code units'));
      return;
    }
    _controller.add(line);
  }

  void _onStreamError(Object error) {
    if (!_controller.isClosed) {
      _controller.addError(McpProtocolError('server output could not be decoded'));
    }
  }

  void _onDone() {
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}
