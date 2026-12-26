/// A bidirectional channel that carries one JSON-RPC message per string.
///
/// Implementations deliver every message the peer sends through [incoming] and
/// close that stream when the channel ends. `McpClient` implements the protocol on top.
abstract interface class McpTransport {
  /// Messages sent by the peer, one JSON text each.
  Stream<String> get incoming;

  /// Sends one JSON-RPC message to the peer.
  ///
  /// Throws `McpTransportClosedError` when the transport is closed.
  Future<void> send(String message);

  /// Releases the underlying channel. Calling it twice has no effect.
  Future<void> close();
}
