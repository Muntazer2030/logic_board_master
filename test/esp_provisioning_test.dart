import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:boardmaster/services/provisioning/esp_provisioning.dart';
import 'package:boardmaster/services/provisioning/proto_lite.dart';

Uint8List _hex(String hex) => Uint8List.fromList([
      for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16),
    ]);

String _toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Replays test/fixtures/provisioning_transcript.json, recorded from
/// Espressif's reference client (ESP-IDF tools/esp_prov). Every request we
/// send must be byte-identical to what that client sent.
class TranscriptTransport implements ProvisioningTransport {
  TranscriptTransport(this.steps);

  final List<Map<String, dynamic>> steps;
  int next = 0;

  @override
  Future<Uint8List> exchange(String endpoint, Uint8List request) async {
    expect(next, lessThan(steps.length), reason: 'more requests than the reference client sent');
    final step = steps[next++];
    expect(endpoint, step['endpoint'], reason: 'step $next endpoint');
    expect(_toHex(request), step['request'], reason: 'step $next request bytes');
    return _hex(step['response'] as String);
  }
}

/// Answers each request with the next scripted reply.
class _ScriptedTransport implements ProvisioningTransport {
  _ScriptedTransport(this.replies);

  final List<Uint8List Function(Uint8List request)> replies;
  int calls = 0;

  @override
  Future<Uint8List> exchange(String endpoint, Uint8List request) async =>
      replies[calls++](request);
}

void main() {
  final transcript = jsonDecode(
    File('test/fixtures/provisioning_transcript.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final steps = (transcript['steps'] as List).cast<Map<String, dynamic>>();

  EspProvisioningSession session(ProvisioningTransport transport, {String? pop}) =>
      EspProvisioningSession(
        transport,
        proofOfPossession: pop ?? transcript['pop'] as String,
        clientPrivateKey: _hex(transcript['client_private_key'] as String),
      );

  test('matches Espressif\'s reference client byte for byte', () async {
    final transport = TranscriptTransport(steps);
    final provisioning = session(transport);

    await provisioning.establish();
    expect(provisioning.isEstablished, isTrue);

    final reply = await provisioning.sendLabConfig(
      jsonDecode(transcript['lab_config'] as String) as Map<String, Object?>,
    );
    expect(reply['status'], 'ok');

    await provisioning.setWifi(
      transcript['ssid'] as String,
      transcript['passphrase'] as String,
    );
    await provisioning.applyWifi();

    final status = await provisioning.waitForWifi(interval: Duration.zero);
    expect(status.state, WifiState.connected);
    expect(status.ipAddress, '192.168.0.123');
    expect(transport.next, steps.length, reason: 'every recorded step was used');
  });

  test('a board that drops our proof means a wrong PoP, and no session', () async {
    // What a real board does on a PoP mismatch: answer the key exchange,
    // then fail the proof request.
    final transport = _ScriptedTransport([
      (_) => _hex(steps[0]['response'] as String),
      (_) => throw Exception('GATT write failed'),
    ]);
    final provisioning = session(transport, pop: 'not-the-code');

    await expectLater(
      provisioning.establish(),
      throwsA(isA<ProvisioningException>().having(
        (e) => e.message,
        'message',
        contains('proof of possession'),
      )),
    );
    expect(provisioning.isEstablished, isFalse);
  });

  test('a board that cannot prove itself gets no Wi-Fi password', () async {
    final forged = _hex(steps[1]['response'] as String);
    forged[forged.length - 1] ^= 0xff; // corrupt the device's proof
    final transport = _ScriptedTransport([
      (_) => _hex(steps[0]['response'] as String),
      (_) => forged,
    ]);
    final provisioning = session(transport);

    await expectLater(
      provisioning.establish(),
      throwsA(isA<ProvisioningException>().having(
        (e) => e.message,
        'message',
        contains('could not prove'),
      )),
    );
    expect(provisioning.isEstablished, isFalse);
    await expectLater(provisioning.setWifi('Lab', 'secret'), throwsA(isA<ProvisioningException>()));
    expect(transport.calls, 2, reason: 'the password was never sent');
  });

  test('nothing is sent before a session exists', () async {
    final provisioning = session(TranscriptTransport(const []));
    await expectLater(
      provisioning.setWifi('x', 'y'),
      throwsA(isA<ProvisioningException>()),
    );
  });

  group('proto_lite', () {
    test('round-trips varints, bytes and nested messages', () {
      final bytes = (ProtoWriter()
            ..varint(1, 300)
            ..bytes(2, [1, 2, 3])
            ..message(10, ProtoWriter()..varint(1, 7)))
          .toBytes();
      final parsed = ProtoMessage.parse(bytes);
      expect(parsed.integer(1), 300);
      expect(parsed.bytes(2), [1, 2, 3]);
      expect(parsed.message(10).integer(1), 7);
    });

    test('omits proto3 defaults but keeps an empty oneof message', () {
      expect((ProtoWriter()..varint(1, 0)).toBytes(), isEmpty);
      expect((ProtoWriter()..bytes(2, const [])).toBytes(), isEmpty);
      // CmdGetStatus: field 10, length 0.
      expect((ProtoWriter()..message(10, ProtoWriter())).toBytes(), [0x52, 0x00]);
    });

    test('rejects truncated input', () {
      expect(() => ProtoMessage.parse([0x0a, 0x05, 0x01]), throwsFormatException);
      expect(() => ProtoMessage.parse([0x08, 0x80]), throwsFormatException);
    });
  });
}
