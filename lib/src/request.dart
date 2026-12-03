import 'dart:convert';

import 'method_type.dart';

/// An outbound request envelope.
///
/// [payload] is sent **structured** (encoded once with the whole envelope) — do
/// not pre-stringify a structure into it unless it is meant to be opaque, or it
/// will be double-encoded (see PROTOCOL.md §5).
class Request {
  final String requestId;
  final Object? payload;
  final Map<String, dynamic> header;
  final String route;
  final MethodType method;

  const Request({
    required this.requestId,
    required this.payload,
    required this.header,
    required this.route,
    required this.method,
  });

  Map<String, dynamic> toJson() => {
        'request_id': requestId,
        'payload': payload,
        'header': header,
        'route': route,
        'method': method.wire,
      };

  /// Encode the envelope to a JSON text frame.
  String encode() => jsonEncode(toJson());
}
