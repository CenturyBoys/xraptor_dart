import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:xraptor_client/xraptor_client.dart';

/// A minimal in-Dart xraptor server: echoes GET payloads and pushes one cursored
/// message per SUB, recording the `since` it was given.
void main() {
  late HttpServer server;
  late int port;
  final sinceSeen = <dynamic>[];

  setUp(() async {
    sinceSeen.clear();
    server = await HttpServer.bind('localhost', 0);
    port = server.port;
    server.listen((HttpRequest req) async {
      final ws = await WebSocketTransformer.upgrade(
        req,
        protocolSelector: (protocols) =>
            protocols.isNotEmpty ? protocols.first : null,
      );
      ws.listen((dynamic raw) {
        final env = jsonDecode(raw as String) as Map<String, dynamic>;
        final method = (env['method'] as String).toLowerCase();
        final id = env['request_id'];
        if (method == 'get') {
          ws.add(jsonEncode({
            'request_id': id,
            'payload': env['payload'],
            'header': <String, dynamic>{},
            'method': 'get',
          }));
        } else if (method == 'sub') {
          sinceSeen.add((env['header'] as Map)['since']);
          ws.add(jsonEncode({
            'request_id': id,
            'payload': 'm1',
            'header': {'cursor': '1'},
            'method': 'sub',
          }));
        }
      });
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('get round-trips a structured payload', () async {
    final client = XRaptorClient('ws://localhost:$port');
    final reply = await client.get('/echo', payload: {'x': 1});
    expect(reply.payload, {'x': 1});
    await client.close();
  });

  test('subscribe receives a pushed message carrying a cursor', () async {
    final client = XRaptorClient('ws://localhost:$port');
    final sub = await client.subscribe('/stream', requestId: 'room-1');
    final message = await sub.stream.first;
    expect(message.payload, 'm1');
    expect(message.header['cursor'], '1');
    await client.close();
    // first subscribe carries no cursor yet
    expect(sinceSeen.first, isNull);
  });
}
