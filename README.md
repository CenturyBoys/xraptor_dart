# xraptor_client (Dart)

A small Dart/Flutter client for the [x-raptor](https://github.com/CenturyBoys/x-raptor)
WebSocket framework: HTTP-like routes (`get`/`post`/`put`), streaming
subscriptions (`sub`/`unsub`), automatic reconnection and **resume** — all over the
language-agnostic [`xraptor.v1` protocol](https://github.com/CenturyBoys/x-raptor/blob/main/PROTOCOL.md).

> Repo: `CenturyBoys/xraptor_dart` · package: `xraptor_client`

## Install

Until it is published to pub.dev, depend on it from Git:

```yaml
dependencies:
  xraptor_client:
    git:
      url: https://github.com/CenturyBoys/xraptor_dart.git
```

## Quick start

```dart
import 'package:xraptor_client/xraptor_client.dart';

final client = XRaptorClient('ws://localhost:8765');

// one-shot request/response (structured payload, encoded once)
final reply = await client.get('/echo', payload: {'hi': 'there'});
print(reply.payload);

// a resumable subscription — pass a stable requestId so it resumes on reconnect
final sub = await client.subscribe('/chat', requestId: 'room-42', payload: {'room': '42'});
sub.stream.listen((message) => print(message.payload));

// ...later
await sub.cancel();
await client.close();
```

## Features

- **Methods**: `get` / `post` / `put` (one reply, with timeout) and
  `subscribe` / `unsubscribe` (a `Stream<Response>`).
- **Structured payloads**: sent as real objects — encoded once, no escaped
  JSON-in-JSON.
- **Reconnection**: exponential backoff; re-sends active subscriptions on
  reconnect. Observe `client.states`.
- **Resume**: tracks each subscription's `cursor` and replays it as `since` on
  reconnect, so a resumable server backend (Redis Streams) can deliver what was
  missed. Reuse a stable `requestId` per subscription.
- **Content negotiation**: offers the `xraptor.v1+json` subprotocol by default.

## Protocol

This client conforms to the
[`xraptor.v1` wire protocol](https://github.com/CenturyBoys/x-raptor/blob/main/PROTOCOL.md).
Any conformant server/client interoperates.

## Development

```shell
dart pub get
dart analyze
dart test
```

## License

Apache-2.0. See [LICENSE](./LICENSE).
