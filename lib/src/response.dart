import 'dart:convert';

import 'method_type.dart';

/// An inbound response envelope.
class Response {
  final String requestId;
  final dynamic payload;
  final Map<String, dynamic> header;
  final MethodType method;

  /// Set by the client when a request gets no server reply (e.g. the connection
  /// dropped). Server responses do not carry this field.
  final int? errorCode;

  const Response({
    required this.requestId,
    required this.payload,
    required this.header,
    required this.method,
    this.errorCode,
  });

  factory Response.fromJson(Map<String, dynamic> json) => Response(
        requestId: json['request_id'] as String? ?? '',
        payload: json['payload'],
        header: (json['header'] as Map?)?.cast<String, dynamic>() ?? {},
        method: MethodTypeWire.parse(json['method'] as String? ?? 'unknown'),
        errorCode: json['error_code'] as int?,
      );

  /// The resume cursor (message id) carried by subscription deliveries, if any.
  String? get cursor => header['cursor'] as String?;

  static Response decode(String raw) =>
      Response.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
