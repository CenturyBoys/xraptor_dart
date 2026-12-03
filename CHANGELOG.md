# Changelog

## 0.1.0

- Initial release: Dart/Flutter client for x-raptor implementing the `xraptor.v1`
  protocol.
- One-shot `get`/`post`/`put` (with timeout) and streaming `subscribe`/`unsubscribe`.
- Structured payloads (encoded once), JSON subprotocol negotiation
  (`xraptor.v1+json`).
- Automatic reconnection with exponential backoff and a connection-state stream.
- Subscription **resume**: tracks `header.cursor` and replays it as `header.since`
  on reconnect.
