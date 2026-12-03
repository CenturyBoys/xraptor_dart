import 'dart:convert';

import 'package:test/test.dart';
import 'package:xraptor_client/xraptor_client.dart';

void main() {
  group('Request', () {
    test('encodes a structured payload once (no double-encoding)', () {
      final request = Request(
        requestId: 'r1',
        payload: {'text': 'hi', 'n': 1},
        header: {'token': 't'},
        route: '/chat',
        method: MethodType.post,
      );
      final decoded = jsonDecode(request.encode()) as Map<String, dynamic>;
      expect(decoded['request_id'], 'r1');
      expect(decoded['payload'], {'text': 'hi', 'n': 1}); // object, not a string
      expect(decoded['route'], '/chat');
      expect(decoded['method'], 'post');
      expect(decoded['header'], {'token': 't'});
    });

    test('keeps a string payload verbatim', () {
      final request = Request(
        requestId: 'r1',
        payload: 'opaque',
        header: {},
        route: '/r',
        method: MethodType.get,
      );
      expect((jsonDecode(request.encode()) as Map)['payload'], 'opaque');
    });
  });

  group('Response', () {
    test('decodes fields, payload and cursor', () {
      final response = Response.decode(
        '{"request_id":"r1","payload":{"ok":true},'
        '"header":{"cursor":"7-0"},"method":"SUB"}',
      );
      expect(response.requestId, 'r1');
      expect(response.payload, {'ok': true});
      expect(response.method, MethodType.sub); // case-insensitive
      expect(response.cursor, '7-0');
    });

    test('tolerates a missing header and unknown method', () {
      final response = Response.decode('{"request_id":"r","payload":"","method":"zzz"}');
      expect(response.header, <String, dynamic>{});
      expect(response.method, MethodType.unknown);
      expect(response.cursor, isNull);
    });
  });

  group('MethodType', () {
    test('parse is case-insensitive and falls back to unknown', () {
      expect(MethodTypeWire.parse('GET'), MethodType.get);
      expect(MethodTypeWire.parse('unsub'), MethodType.unsub);
      expect(MethodTypeWire.parse('teleport'), MethodType.unknown);
    });
  });
}
