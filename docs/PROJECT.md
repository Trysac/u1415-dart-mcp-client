# Project record

## Objective

Provide a small, dependency-free MCP client in Dart for Flutter apps. It lists the tools of an MCP server and calls them over HTTP or stdio, and it reports protocol and transport errors as distinct exceptions.

## Scope

- In scope: the MCP client handshake (`initialize` with `notifications/initialized`), `tools/list` and `tools/call` with typed results, an `McpTransport` interface, the `HttpTransport` (JSON POST) and `StdioTransport` (child process) implementations, and the `McpError` family with stable codes. The public API is documented in [README.md](../README.md) and covered by tests.
- Out of scope: server-sent event streams and session identifiers in the HTTP transport, dependencies outside the Dart SDK, and any feature that needs I/O without an accepted ADR.

## Timeline

| Date | Event |
|---|---|
| 2026 | Repository created from the factory utility template. |

## Effort metrics

Measured values only; a value that has not been measured stays "pending measurement".

| Metric | Value |
|---|---|
| Tokens (input / output) | 202076 / 242776 |
| Hours (human) | pending measurement |
| Cost (USD) | 0.1845 |

## Factory run u1415 (measured from API usage)

| Date (UTC) | Phase | Model | Batch | Input | Output | Cache write | Cache read | Cost (USD) |
|---|---|---|---|---|---|---|---|---|
| 2026-12-15 | generation | claude-haiku-5-5 | yes | 804 | 128000 | 5459 | 0 | 0.0326 |
| 2026-12-16 | generation | claude-haiku-5-5 | yes | 804 | 101636 | 0 | 5459 | 0.0255 |
| 2026-12-16 | fix-1 | claude-sonnet-5-5 | yes | 14 | 1201 | 25764 | 101859 | 0.0626 |
| 2026-12-16 | audit | claude-sonnet-5-5 | yes | 10 | 1446 | 24656 | 73629 | 0.0602 |
| 2026-12-16 | docs | claude-haiku-5-5 | yes | 19497 | 10493 | 0 | 0 | 0.0036 |

Total: $0.1845. Prices: Anthropic list prices. Providers serve the current version of each model id, so the date tells which version answered; versions, launch stages and price sources per line are in the factory's model register (docs/MODELS.md).

### Run summary

| Field | Value |
|---|---|
| Configuration | config-3 |
| Generation model | claude-haiku-5-5 |
| Generation effort | medium |
| Fix rounds | 2 |
| Elapsed (queue to ready) | 407.9 min |

| Round | Gate results |
|---|---|
| 0 | format ok, lint failed |
| 1 | format ok, lint ok, semgrep ok, tests ok, docs ok, secrets ok, audit ok, osv ok |
| 2 | format ok, lint ok, semgrep ok, tests ok, docs ok, secrets ok, audit ok, osv ok |
