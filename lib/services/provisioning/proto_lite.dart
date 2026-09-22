import 'dart:typed_data';

/// Just enough protobuf for ESP-IDF's provisioning messages.
///
/// They are a handful of small messages with varint and bytes fields, so a
/// generated-code dependency (and its build step) would cost more than it
/// saves. Field numbers come from ESP-IDF's session.proto, sec1.proto and
/// wifi_config.proto; comments name the field where it is used.
class ProtoWriter {
  final BytesBuilder _out = BytesBuilder(copy: false);

  void _varint(int value) {
    var v = value;
    while (v >= 0x80) {
      _out.addByte((v & 0x7f) | 0x80);
      v >>= 7;
    }
    _out.addByte(v);
  }

  void _key(int field, int wireType) => _varint((field << 3) | wireType);

  /// proto3 leaves a zero-valued scalar out entirely, as the reference
  /// encoder does. Byte-identical output matters: the board is tested
  /// against transcripts recorded from Espressif's own client.
  void varint(int field, int value) {
    if (value == 0) return;
    _key(field, 0);
    _varint(value);
  }

  /// A bytes or string field. Empty ones are left out, as proto3 does.
  void bytes(int field, List<int> value) {
    if (value.isEmpty) return;
    _key(field, 2);
    _varint(value.length);
    _out.add(value);
  }

  /// An embedded message. Written even when empty, because a set `oneof`
  /// member is encoded that way (CmdGetStatus is an empty message).
  void message(int field, ProtoWriter inner) {
    final encoded = inner.toBytes();
    _key(field, 2);
    _varint(encoded.length);
    _out.add(encoded);
  }

  Uint8List toBytes() => _out.toBytes();
}

/// A decoded message: field number to its values, in order.
class ProtoMessage {
  ProtoMessage._(this._fields);

  final Map<int, List<Object>> _fields;

  static ProtoMessage parse(List<int> data) {
    final fields = <int, List<Object>>{};
    var i = 0;

    int readVarint() {
      var result = 0;
      var shift = 0;
      while (true) {
        if (i >= data.length) {
          throw const FormatException('Truncated varint');
        }
        final byte = data[i++];
        result |= (byte & 0x7f) << shift;
        if (byte & 0x80 == 0) return result;
        shift += 7;
        if (shift > 63) throw const FormatException('Varint too long');
      }
    }

    while (i < data.length) {
      final key = readVarint();
      final field = key >> 3;
      final wireType = key & 7;
      final Object value;
      switch (wireType) {
        case 0:
          value = readVarint();
        case 2:
          final length = readVarint();
          if (i + length > data.length) {
            throw const FormatException('Truncated field');
          }
          value = Uint8List.fromList(data.sublist(i, i + length));
          i += length;
        case 1:
          i += 8; // fixed64, unused by these messages
          continue;
        case 5:
          i += 4; // fixed32, unused by these messages
          continue;
        default:
          throw FormatException('Unsupported wire type $wireType');
      }
      fields.putIfAbsent(field, () => []).add(value);
    }
    return ProtoMessage._(fields);
  }

  bool has(int field) => _fields.containsKey(field);

  /// A varint field, or 0 (the proto3 default) when absent.
  int integer(int field) {
    final values = _fields[field];
    return values == null ? 0 : values.last as int;
  }

  /// A bytes field, or empty when absent.
  Uint8List bytes(int field) {
    final values = _fields[field];
    return values == null ? Uint8List(0) : values.last as Uint8List;
  }

  /// An embedded message, or an empty one when absent.
  ProtoMessage message(int field) => ProtoMessage.parse(bytes(field));
}
