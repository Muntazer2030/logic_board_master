import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api_service.dart';
import 'app_config.dart';

/// What the lab host announces about itself.
class LabBeacon {
  const LabBeacon({
    required this.serverUrl,
    required this.mqttHost,
    required this.mqttPort,
  });

  final String serverUrl;
  final String mqttHost;
  final int mqttPort;
}

/// Finds the lab PC on the local network.
///
/// The lab host (`host/start_host.py`) broadcasts a small JSON beacon on
/// UDP [port] every 2 seconds. Hearing one gives both the server address and
/// the MQTT broker, so nobody has to type an IP address.
class LabDiscovery {
  static const int port = 50505;
  static const String service = 'smartlogic-lab';

  /// Listens for a beacon, returning null when none arrives within [timeout].
  static Future<LabBeacon?> find({
    Duration timeout = const Duration(seconds: 5),
    int listenPort = port,
  }) async {
    final RawDatagramSocket socket;
    try {
      socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        listenPort,
        reuseAddress: true,
      );
    } on SocketException {
      return null;
    }

    final found = Completer<LabBeacon?>();
    final timer = Timer(timeout, () {
      if (!found.isCompleted) found.complete(null);
    });

    final subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      final beacon = parse(datagram.data);
      if (beacon != null && !found.isCompleted) found.complete(beacon);
    });

    final result = await found.future;
    timer.cancel();
    await subscription.cancel();
    socket.close();
    return result;
  }

  /// Parses one datagram. Anything that is not a lab beacon gives null.
  static LabBeacon? parse(List<int> data) {
    try {
      final message = jsonDecode(utf8.decode(data));
      if (message is! Map || message['service'] != service) return null;

      final api = message['api'];
      final host = message['mqtt_host'];
      if (api is! String || api.isEmpty || host is! String || host.isEmpty) {
        return null;
      }
      final mqttPort = message['mqtt_port'];
      return LabBeacon(
        serverUrl: api,
        mqttHost: host,
        mqttPort: mqttPort is int && mqttPort > 0 ? mqttPort : 1883,
      );
    } catch (_) {
      return null;
    }
  }

  /// Points the app at the lab host a beacon described.
  static Future<void> apply(LabBeacon beacon) async {
    await AppConfig.setServerUrl(beacon.serverUrl);
    await AppConfig.setMqttBroker(beacon.mqttHost, beacon.mqttPort);
  }

  /// Asks the saved server which broker the lab uses. Keeps the current
  /// broker, and returns false, when the server cannot be reached or is an
  /// older build without `/api/lab-config`.
  static Future<bool> refreshBrokerFromServer() async {
    try {
      final response = await ApiService.get('/api/lab-config')
          .timeout(const Duration(seconds: 4));
      if (response is! Map) return false;
      final host = response['mqtt_host'];
      final mqttPort = response['mqtt_port'];
      if (host is! String || host.isEmpty) return false;
      await AppConfig.setMqttBroker(
        host,
        mqttPort is int && mqttPort > 0 ? mqttPort : 1883,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// False for addresses meaning "this machine". Right for BoardMaster
  /// talking to a lab host on the same PC, useless to a board, which would
  /// only reach itself.
  static bool isUsableBoardBroker(String host) {
    final h = host.trim().toLowerCase();
    return h.isNotEmpty &&
        !h.startsWith('127.') &&
        h != 'localhost' &&
        h != '0.0.0.0' &&
        h != '::1';
  }

  /// Whether two IPv4 addresses look like the same home or lab network
  /// (same first three numbers, the usual 255.255.255.0 router). A hint for
  /// warnings, not a routing decision; null when either is not IPv4.
  static bool? looksLikeSameNetwork(String a, String b) {
    List<int>? octets(String ip) {
      final parts = ip.trim().split('.');
      if (parts.length != 4) return null;
      final numbers = parts.map(int.tryParse).toList();
      if (numbers.any((n) => n == null || n < 0 || n > 255)) return null;
      return numbers.cast<int>();
    }

    final x = octets(a);
    final y = octets(b);
    if (x == null || y == null) return null;
    return x[0] == y[0] && x[1] == y[1] && x[2] == y[2];
  }

  /// The broker address to hand to a board during setup, or null to leave
  /// it to the board's own discovery. Asks the server first: on the lab PC
  /// this app talks to it through loopback, and only the server knows its
  /// address on the network.
  static Future<({String host, int port})?> brokerForBoards() async {
    try {
      final response = await ApiService.get('/api/lab-config')
          .timeout(const Duration(seconds: 4));
      if (response is Map) {
        final host = response['board_mqtt_host'];
        final port = response['mqtt_port'];
        if (host is String && isUsableBoardBroker(host)) {
          return (host: host, port: port is int && port > 0 ? port : 1883);
        }
      }
    } catch (_) {
      // Fall through to what this app already knows.
    }
    if (AppConfig.hasSavedServer && isUsableBoardBroker(AppConfig.mqttBroker)) {
      return (host: AppConfig.mqttBroker, port: AppConfig.mqttPort);
    }
    return null;
  }

  /// Run at start-up without blocking it. On a device that has never been
  /// set up, looks for the lab host; otherwise refreshes the broker from the
  /// saved server so a changed lab setup is picked up.
  static Future<void> autoConfigure() async {
    if (!AppConfig.hasSavedServer) {
      final beacon = await find(timeout: const Duration(seconds: 4));
      if (beacon != null) {
        await apply(beacon);
        return;
      }
    }
    await refreshBrokerFromServer();
  }
}
