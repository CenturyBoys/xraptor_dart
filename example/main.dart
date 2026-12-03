import 'package:xraptor_client/xraptor_client.dart';

Future<void> main() async {
  final client = XRaptorClient('ws://localhost:8765');

  // One-shot request/response.
  final reply = await client.get('/echo', payload: {'hi': 'there'});
  print('echo -> ${reply.payload}');

  // A resumable subscription: use a stable requestId so it resumes on reconnect.
  final sub = await client.subscribe(
    '/chat',
    requestId: 'room-42',
    payload: {'room': '42'},
  );
  final listener = sub.stream.listen((message) {
    print('message -> ${message.payload} (cursor=${message.header['cursor']})');
  });

  await Future<void>.delayed(const Duration(seconds: 5));

  await listener.cancel();
  await sub.cancel();
  await client.close();
}
