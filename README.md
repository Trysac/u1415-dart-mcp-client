# dart-mcp-client

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/Trysac/u1415-dart-mcp-client/actions/workflows/ci.yml/badge.svg)](https://github.com/Trysac/u1415-dart-mcp-client/actions/workflows/ci.yml)

Minimal MCP client in Dart for Flutter apps: tool discovery, calls, HTTP and stdio transports and error handling

## Problem

Describe in two or three sentences the concrete problem this utility solves, who hits it, and what
they do today without it. Replace this paragraph when the first real feature lands.

## Install

```sh
dart pub add trysac_dart_mcp_client
```

Until it is published on pub.dev, depend on a release tag in `pubspec.yaml`:

```yaml
dependencies:
  trysac_dart_mcp_client:
    git:
      url: https://github.com/Trysac/u1415-dart-mcp-client.git
      ref: v0.1.0
```

Requires Dart 3.14 or newer. No dependencies outside the Dart SDK.

## Usage

```dart
import 'package:trysac_dart_mcp_client/trysac_dart_mcp_client.dart';

void main() {
  // normalize trims surrounding whitespace and lower-cases the text.
  print(normalize('  Hello World ')); // hello world

  // Blank input is rejected explicitly instead of returning an empty string.
  normalize('   '); // throws BlankInputError ("input is blank")
}
```

## Documentation

- [Architecture](docs/ARCHITECTURE.md) and [decisions](docs/decisions/)
- [Testing](docs/TESTING.md) and [security](docs/SECURITY.md)
- [Project record](docs/PROJECT.md) and [stack](docs/STACK.md)
- [Changelog](CHANGELOG.md) and [contributing guide](CONTRIBUTING.md)

## License

[MIT](LICENSE) (c) 2026 Miguel Gomez
