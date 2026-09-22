import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'proto_lite.dart';

/// Carries one request to a named endpoint on the board and returns its
/// reply. Over BLE each endpoint is a GATT characteristic; tests use a
/// recorded transcript instead.
abstract class ProvisioningTransport {
  Future<Uint8List> exchange(String endpoint, Uint8List request);
}

class ProvisioningException implements Exception {
  const ProvisioningException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Where the board's Wi-Fi connection attempt stands.
enum WifiState { connected, connecting, disconnected, failed }

class WifiStatus {
  const WifiStatus(this.state, {this.ipAddress, this.failure});

  final WifiState state;
  final String? ipAddress;

  /// Why a failed attempt failed, in words an instructor can act on.
  final String? failure;
}

/// ESP-IDF's Wi-Fi provisioning protocol with security scheme 1: an X25519
/// key exchange mixed with a proof of possession, then AES-256-CTR.
///
/// This matches ESP-IDF 5.x `wifi_provisioning` and Espressif's reference
/// client (`tools/esp_prov`). The test suite replays a transcript recorded
/// from that client, so any drift from it fails a test rather than a lab.
class EspProvisioningSession {
  EspProvisioningSession(
    this._transport, {
    required String proofOfPossession,
    List<int>? clientPrivateKey,
  })  : _pop = utf8.encode(proofOfPossession),
        _fixedPrivateKey = clientPrivateKey;

  final ProvisioningTransport _transport;
  final List<int> _pop;
  final List<int>? _fixedPrivateKey; // tests only: a pinned key

  static final _aes = AesCtr.with256bits(macAlgorithm: MacAlgorithm.empty);

  SecretKey? _key;
  List<int> _counter = const [];

  /// Keystream bytes used so far. Both directions share one stream, in the
  /// order the messages are exchanged, exactly as the board's mbedtls
  /// context does.
  int _streamOffset = 0;

  bool get isEstablished => _key != null;

  // ------------------------------------------------------------------
  // Session (endpoint "prov-session")
  // ------------------------------------------------------------------
  Future<void> establish() async {
    _key = null;
    try {
      await _handshake();
    } catch (_) {
      // Whatever went wrong, a half-built session must never count as a
      // secure one.
      _key = null;
      _streamOffset = 0;
      rethrow;
    }
  }

  Future<void> _handshake() async {
    final x25519 = X25519();
    final keyPair = _fixedPrivateKey != null
        ? await x25519.newKeyPairFromSeed(_fixedPrivateKey)
        : await x25519.newKeyPair();
    final clientPublic = (await keyPair.extractPublicKey()).bytes;

    // SessionData { sec_ver = 1, sec1 = Sec1Payload { msg = Command0,
    //               sc0 = SessionCmd0 { client_pubkey } } }
    final command0 = ProtoWriter()
      ..varint(2, 1)
      ..message(11, ProtoWriter()..message(20, ProtoWriter()..bytes(1, clientPublic)));
    final reply0 = ProtoMessage.parse(
      await _transport.exchange('prov-session', command0.toBytes()),
    );
    if (reply0.integer(2) != 1) {
      throw const ProvisioningException(
        'The board is not using security scheme 1. Is it running the lab firmware?',
      );
    }
    final response0 = reply0.message(11).message(21);
    if (response0.integer(1) != 0) {
      throw ProvisioningException(
        'The board refused the session (status ${response0.integer(1)}).',
      );
    }
    final devicePublic = response0.bytes(2);
    final deviceRandom = response0.bytes(3);
    if (devicePublic.length != 32 || deviceRandom.length != 16) {
      throw const ProvisioningException('The board sent a malformed session reply.');
    }

    final shared = await x25519.sharedSecretKey(
      keyPair: keyPair,
      remotePublicKey: SimplePublicKey(devicePublic, type: KeyPairType.x25519),
    );
    final sharedBytes = await shared.extractBytes();
    final popDigest = (await Sha256().hash(_pop)).bytes;
    _key = SecretKey([
      for (var i = 0; i < 32; i++) sharedBytes[i] ^ popDigest[i],
    ]);
    _counter = deviceRandom;
    _streamOffset = 0;

    // Proves we hold the key: the device's public key, encrypted.
    final command1 = ProtoWriter()
      ..varint(2, 1)
      ..message(
        11,
        ProtoWriter()
          ..varint(1, 2) // Session_Command1
          ..message(22, ProtoWriter()..bytes(2, await _crypt(devicePublic))),
      );
    const wrongPop = ProvisioningException(
      'The board rejected the proof of possession (PoP). Check the code for this board.',
    );
    final Uint8List reply1Bytes;
    try {
      reply1Bytes = await _transport.exchange('prov-session', command1.toBytes());
    } on ProvisioningException {
      rethrow;
    } on Exception {
      // On a PoP mismatch the board drops the request instead of replying.
      throw wrongPop;
    }
    final response1 = ProtoMessage.parse(reply1Bytes).message(11).message(23);
    if (response1.integer(1) != 0) throw wrongPop;

    // And the device proves it back: our public key, encrypted.
    final deviceProof = await _crypt(response1.bytes(3));
    if (!_sameBytes(deviceProof, clientPublic)) {
      throw const ProvisioningException(
        'The board could not prove its identity, so nothing was sent to it.',
      );
    }
  }

  // ------------------------------------------------------------------
  // Custom endpoint "lab-config"
  // ------------------------------------------------------------------
  /// Sends the lab details (broker address, bench id) to the board's
  /// custom endpoint and returns its JSON reply.
  Future<Map<String, dynamic>> sendLabConfig(Map<String, Object?> config) async {
    final reply = await _secureExchange(
      'lab-config',
      utf8.encode(jsonEncode(config)),
    );
    // The board replies with a C string, terminator included.
    var end = reply.length;
    while (end > 0 && reply[end - 1] == 0) {
      end--;
    }
    final decoded = jsonDecode(utf8.decode(reply.sublist(0, end)));
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  // ------------------------------------------------------------------
  // Wi-Fi (endpoint "prov-config")
  // ------------------------------------------------------------------
  Future<void> setWifi(String ssid, String passphrase) async {
    // WiFiConfigPayload { msg = TypeCmdSetConfig, cmd_set_config = {
    //                     ssid, passphrase } }
    final request = ProtoWriter()
      ..varint(1, 2)
      ..message(
        12,
        ProtoWriter()
          ..bytes(1, utf8.encode(ssid))
          ..bytes(2, utf8.encode(passphrase)),
      );
    final reply = await _config(request);
    final status = reply.message(13).integer(1);
    if (status != 0) {
      throw ProvisioningException('The board rejected the Wi-Fi settings (status $status).');
    }
  }

  Future<void> applyWifi() async {
    // WiFiConfigPayload { msg = TypeCmdApplyConfig }
    final reply = await _config(ProtoWriter()..varint(1, 4));
    final status = reply.message(15).integer(1);
    if (status != 0) {
      throw ProvisioningException('The board could not start Wi-Fi (status $status).');
    }
  }

  Future<WifiStatus> wifiStatus() async {
    // WiFiConfigPayload { msg = TypeCmdGetStatus, cmd_get_status = {} }
    final reply = await _config(ProtoWriter()..message(10, ProtoWriter()));
    final status = reply.message(11);

    switch (status.integer(2)) {
      case 0:
        final connected = status.message(11);
        final ip = utf8.decode(connected.bytes(1), allowMalformed: true);
        return WifiStatus(WifiState.connected, ipAddress: ip.isEmpty ? null : ip);
      case 1:
        return const WifiStatus(WifiState.connecting);
      case 2:
        return const WifiStatus(WifiState.disconnected);
      default:
        final reason = status.integer(10);
        return WifiStatus(
          WifiState.failed,
          failure: reason == 0
              ? 'Wrong Wi-Fi password.'
              : 'The board cannot see that Wi-Fi network. Check the name, '
                  'and that it is a 2.4 GHz network.',
        );
    }
  }

  /// Polls until the board is on Wi-Fi, has failed, or [timeout] passes.
  Future<WifiStatus> waitForWifi({
    Duration timeout = const Duration(seconds: 30),
    Duration interval = const Duration(seconds: 2),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final status = await wifiStatus();
      if (status.state == WifiState.connected || status.state == WifiState.failed) {
        return status;
      }
      if (DateTime.now().isAfter(deadline)) {
        return const WifiStatus(
          WifiState.failed,
          failure: 'The board did not join the Wi-Fi in time.',
        );
      }
      await Future<void>.delayed(interval);
    }
  }

  // ------------------------------------------------------------------
  // Plumbing
  // ------------------------------------------------------------------
  Future<ProtoMessage> _config(ProtoWriter request) async =>
      ProtoMessage.parse(await _secureExchange('prov-config', request.toBytes()));

  Future<Uint8List> _secureExchange(String endpoint, List<int> plain) async {
    if (_key == null) {
      throw const ProvisioningException('No secure session with the board yet.');
    }
    final reply = await _transport.exchange(endpoint, await _crypt(plain));
    return _crypt(reply);
  }

  /// AES-CTR in either direction, continuing the shared keystream.
  Future<Uint8List> _crypt(List<int> data) async {
    final box = await _aes.encrypt(
      data,
      secretKey: _key!,
      nonce: _counter,
      keyStreamIndex: _streamOffset,
    );
    _streamOffset += data.length;
    return Uint8List.fromList(box.cipherText);
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
