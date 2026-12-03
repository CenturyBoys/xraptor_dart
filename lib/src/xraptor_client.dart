import 'dart:async';

import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/status.dart' as ws_status;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'method_type.dart';
import 'request.dart';
import 'response.dart';

/// Lifecycle of the client's connection.
enum XRaptorConnectionState { disconnected, connecting, connected, reconnecting }

class _Subscription {
  final String route;
  final Object? payload;
  final Map<String, dynamic> header;
  final StreamController<Response> controller;

  _Subscription(this.route, this.payload, this.header, this.controller);
}

/// A live subscription: listen to [stream]; call [cancel] to unsubscribe.
class XRaptorSubscription {
  final String requestId;
  final Stream<Response> stream;
  final Future<void> Function() _cancel;

  XRaptorSubscription(this.requestId, this.stream, this._cancel);

  Future<void> cancel() => _cancel();
}

/// Async x-raptor client with automatic reconnection and subscription resume.
///
/// Implements the `xraptor.v1` protocol (see PROTOCOL.md): one-shot
/// `get`/`post`/`put`, streaming `sub`/`unsub`, structured payloads, and
/// cursor/`since` resume across reconnects.
class XRaptorClient {
  final Uri endpoint;
  final List<String> protocols;
  final bool reconnect;
  final Duration initialBackoff;
  final Duration maxBackoff;

  final _uuid = const Uuid();
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;

  final Map<String, _Subscription> _subs = {};
  final Map<String, String> _cursors = {};
  final Map<String, Completer<Response>> _pending = {};

  final StreamController<XRaptorConnectionState> _stateController =
      StreamController<XRaptorConnectionState>.broadcast();
  XRaptorConnectionState _state = XRaptorConnectionState.disconnected;

  bool _closed = false;
  bool _everConnected = false;
  Completer<void> _connected = Completer<void>();

  XRaptorClient(
    String endpoint, {
    this.protocols = const ['xraptor.v1+json'],
    this.reconnect = true,
    this.initialBackoff = const Duration(milliseconds: 500),
    this.maxBackoff = const Duration(seconds: 30),
  }) : endpoint = Uri.parse(endpoint) {
    unawaited(_run());
  }

  /// Connection-state changes (broadcast).
  Stream<XRaptorConnectionState> get states => _stateController.stream;

  XRaptorConnectionState get state => _state;

  void _setState(XRaptorConnectionState value) {
    _state = value;
    if (!_stateController.isClosed) _stateController.add(value);
  }

  Future<void> _run() async {
    var backoff = initialBackoff;
    while (!_closed) {
      _setState(_everConnected
          ? XRaptorConnectionState.reconnecting
          : XRaptorConnectionState.connecting);
      final closedByPeer = Completer<void>();
      try {
        final channel = WebSocketChannel.connect(endpoint, protocols: protocols);
        await channel.ready;
        _channel = channel;
        _everConnected = true;
        backoff = initialBackoff;
        await _resubscribe();
        _setState(XRaptorConnectionState.connected);
        if (!_connected.isCompleted) _connected.complete();

        _socketSub = channel.stream.listen(
          _handle,
          onError: (_) {
            if (!closedByPeer.isCompleted) closedByPeer.complete();
          },
          onDone: () {
            if (!closedByPeer.isCompleted) closedByPeer.complete();
          },
          cancelOnError: true,
        );
        await closedByPeer.future;
      } catch (_) {
        // connect/ready failed; fall through to backoff + retry
      }

      await _teardownChannel();
      _setState(XRaptorConnectionState.disconnected);
      if (_closed || !reconnect) break;
      // Re-arm the readiness gate so new sends wait for the next connection.
      if (_connected.isCompleted) _connected = Completer<void>();
      await Future<void>.delayed(backoff);
      final doubled = backoff * 2;
      backoff = doubled > maxBackoff ? maxBackoff : doubled;
    }
    _closed = true;
    if (!_connected.isCompleted) _connected.complete();
  }

  Future<void> _teardownChannel() async {
    await _socketSub?.cancel();
    _socketSub = null;
    try {
      await _channel?.sink.close(ws_status.normalClosure);
    } catch (_) {
      // ignore
    }
    _channel = null;
  }

  void _handle(dynamic raw) {
    final Response response;
    try {
      response = Response.decode(raw as String);
    } catch (_) {
      return; // drop undecodable frames
    }
    final cursor = response.cursor;
    if (cursor != null) _cursors[response.requestId] = cursor;

    final completer = _pending.remove(response.requestId);
    if (completer != null && !completer.isCompleted) {
      completer.complete(response);
      return;
    }
    final sub = _subs[response.requestId];
    if (sub != null && !sub.controller.isClosed) {
      sub.controller.add(response);
    }
  }

  Future<void> _ensureReady() async {
    if (_closed) throw StateError('XRaptorClient is closed');
    await _connected.future;
    if (_closed) throw StateError('XRaptorClient is closed');
  }

  void _sendSub(String requestId) {
    final sub = _subs[requestId]!;
    final header = Map<String, dynamic>.from(sub.header);
    final cursor = _cursors[requestId];
    if (cursor != null) header['since'] = cursor; // resume from last seen
    _channel!.sink.add(
      Request(
        requestId: requestId,
        payload: sub.payload,
        header: header,
        route: sub.route,
        method: MethodType.sub,
      ).encode(),
    );
  }

  Future<void> _resubscribe() async {
    for (final id in _subs.keys.toList()) {
      _sendSub(id);
    }
  }

  /// Send a one-shot request (`get`/`post`/`put`) and await its reply.
  Future<Response> request(
    String route,
    MethodType method, {
    Object? payload = '',
    Map<String, dynamic>? header,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final id = _uuid.v4();
    final completer = Completer<Response>();
    _pending[id] = completer;
    try {
      await _ensureReady();
      _channel!.sink.add(
        Request(
          requestId: id,
          payload: payload,
          header: header ?? {},
          route: route,
          method: method,
        ).encode(),
      );
      return await completer.future.timeout(timeout);
    } finally {
      _pending.remove(id);
    }
  }

  Future<Response> get(String route,
          {Object? payload = '', Map<String, dynamic>? header}) =>
      request(route, MethodType.get, payload: payload, header: header);

  Future<Response> post(String route,
          {Object? payload = '', Map<String, dynamic>? header}) =>
      request(route, MethodType.post, payload: payload, header: header);

  Future<Response> put(String route,
          {Object? payload = '', Map<String, dynamic>? header}) =>
      request(route, MethodType.put, payload: payload, header: header);

  /// Open a subscription; messages arrive on [XRaptorSubscription.stream].
  ///
  /// Pass a stable [requestId] for a logical subscription so it resumes across
  /// reconnects (the client replays the last cursor as `since`).
  Future<XRaptorSubscription> subscribe(
    String route, {
    Object? payload = '',
    Map<String, dynamic>? header,
    String? requestId,
  }) async {
    final id = requestId ?? _uuid.v4();
    final controller = StreamController<Response>.broadcast();
    // Wait for a live connection BEFORE registering, so the connect-time
    // _resubscribe() can't also send this sub and double-subscribe it.
    await _ensureReady();
    _subs[id] = _Subscription(
      route,
      payload,
      Map<String, dynamic>.from(header ?? {}),
      controller,
    );
    _sendSub(id);
    return XRaptorSubscription(id, controller.stream, () => unsubscribe(id));
  }

  /// Close a subscription and stop resuming it.
  Future<void> unsubscribe(String requestId) async {
    final sub = _subs.remove(requestId);
    _cursors.remove(requestId);
    if (sub == null) return;
    if (_channel != null && _state == XRaptorConnectionState.connected) {
      try {
        _channel!.sink.add(
          Request(
            requestId: requestId,
            payload: sub.payload,
            header: Map<String, dynamic>.from(sub.header),
            route: sub.route,
            method: MethodType.unsub,
          ).encode(),
        );
      } catch (_) {
        // best effort
      }
    }
    await sub.controller.close();
  }

  /// Stop reconnecting and release all resources.
  Future<void> close() async {
    _closed = true;
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('XRaptorClient is closed'));
      }
    }
    _pending.clear();
    await _teardownChannel();
    for (final sub in _subs.values) {
      await sub.controller.close();
    }
    _subs.clear();
    if (!_connected.isCompleted) _connected.complete();
    if (!_stateController.isClosed) await _stateController.close();
  }
}
