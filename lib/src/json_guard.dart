import 'errors.dart';

/// Maximum nesting depth of objects and arrays accepted in one incoming message.
const int maxJsonDepth = 64;

const int _quote = 0x22;
const int _backslash = 0x5c;
const int _openBrace = 0x7b;
const int _closeBrace = 0x7d;
const int _openBracket = 0x5b;
const int _closeBracket = 0x5d;

/// Throws [McpProtocolError] when [text] nests objects or arrays deeper than [maxDepth].
///
/// The scan runs before decoding, so hostile input cannot exhaust the stack of the decoder.
void checkJsonDepth(String text, {int maxDepth = maxJsonDepth}) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (var index = 0; index < text.length; index++) {
    final unit = text.codeUnitAt(index);
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (unit == _backslash) {
        escaped = true;
      } else if (unit == _quote) {
        inString = false;
      }
      continue;
    }
    if (unit == _quote) {
      inString = true;
    } else if (unit == _openBrace || unit == _openBracket) {
      depth++;
      if (depth > maxDepth) {
        throw McpProtocolError('JSON nesting exceeds $maxDepth levels');
      }
    } else if (unit == _closeBrace || unit == _closeBracket) {
      depth--;
    }
  }
}
