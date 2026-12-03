/// The request/response methods of the xraptor protocol.
///
/// On the wire the method is a case-insensitive string; this client sends the
/// lowercase [name] (the server upper-cases it).
enum MethodType { get, post, put, sub, unsub, unknown }

extension MethodTypeWire on MethodType {
  /// The wire token for this method.
  String get wire => name;

  /// Parse a wire method string (case-insensitive); unknown values map to
  /// [MethodType.unknown] instead of throwing.
  static MethodType parse(String value) {
    final normalized = value.toLowerCase();
    return MethodType.values.firstWhere(
      (m) => m.name == normalized,
      orElse: () => MethodType.unknown,
    );
  }
}
