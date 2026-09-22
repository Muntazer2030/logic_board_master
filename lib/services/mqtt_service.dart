import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import 'app_config.dart';

/// MQTT link used for live signalling only: "an exam has started", "the board
/// finished testing". Nothing that decides a grade travels over this — the
/// server records verdicts straight from the board.
class MqttService {
  static final MqttService _instance = MqttService._internal();
  factory MqttService() => _instance;
  MqttService._internal();

  MqttServerClient? _client;
  String? _clientIdPrefix;
  StreamSubscription<List<MqttReceivedMessage<MqttMessage>>>? _updates;
  bool _isConnecting = false;
  bool _disposed = false;
  Timer? _retryTimer;
  int _retryAttempt = 0;
  final Set<String> _subscriptions = {};

  final StreamController<BoardMessage> _messages =
      StreamController<BoardMessage>.broadcast();
  Stream<BoardMessage> get messages => _messages.stream;

  final StreamController<bool> _connection = StreamController<bool>.broadcast();
  Stream<bool> get connectionStatus => _connection.stream;

  bool get isConnected =>
      _client?.connectionStatus?.state == MqttConnectionState.connected;

  Future<void> init({String? clientIdPrefix}) async {
    _disposed = false;
    _clientIdPrefix = clientIdPrefix;
    final suffix = Random().nextInt(0xFFFFFF).toRadixString(16);
    final clientId =
        '${clientIdPrefix ?? 'smartlogic'}_${DateTime.now().millisecondsSinceEpoch}_$suffix';

    final client = MqttServerClient(AppConfig.mqttBroker, clientId)
      ..port = AppConfig.mqttPort
      ..secure = false
      ..keepAlivePeriod = 30
      ..connectTimeoutPeriod = 10000
      ..autoReconnect = true
      ..resubscribeOnAutoReconnect = true
      ..logging(on: false)
      ..onDisconnected = _onDisconnected
      ..onConnected = _onConnected;

    client.connectionMessage =
        MqttConnectMessage().withClientIdentifier(clientId).startClean();

    _client = client;
    await connect();
  }

  Future<void> connect() async {
    if (_isConnecting || _disposed || _client == null) return;
    _isConnecting = true;

    try {
      final result = await _client!.connect();
      if (result?.state == MqttConnectionState.connected) {
        _retryAttempt = 0;
        _listen();
        // Topics asked for while the broker was unreachable were only
        // remembered, so subscribe to them now.
        for (final topic in _subscriptions) {
          _client!.subscribe(topic, MqttQos.atLeastOnce);
        }
        _connection.add(true);
      } else {
        _connection.add(false);
        _scheduleRetry();
      }
    } catch (_) {
      _connection.add(false);
      _scheduleRetry();
    } finally {
      _isConnecting = false;
    }
  }

  void _listen() {
    // One listener per client. connect() runs again after every failed
    // attempt, and a second listener would deliver every message twice.
    _updates?.cancel();
    _updates = _client!.updates?.listen((events) {
      for (final event in events) {
        final message = event.payload;
        if (message is! MqttPublishMessage) continue;
        final payload =
            MqttPublishPayload.bytesToStringAsString(message.payload.message);
        _messages.add(BoardMessage(event.topic, payload));
      }
    });
  }

  void _onConnected() => _connection.add(true);

  void _onDisconnected() {
    _connection.add(false);
    if (!_disposed) _scheduleRetry();
  }

  /// Backs off instead of hammering the broker every 5 seconds forever.
  void _scheduleRetry() {
    if (_disposed) return;
    _retryTimer?.cancel();
    final seconds = min(30, 2 << min(_retryAttempt, 4));
    _retryAttempt++;
    _retryTimer = Timer(Duration(seconds: seconds), connect);
  }

  void subscribe(String topic) {
    _subscriptions.add(topic);
    if (isConnected) {
      _client!.subscribe(topic, MqttQos.atLeastOnce);
    }
  }

  /// Subscribes to this bench's topics **and** the lab-wide broadcast topic.
  ///
  /// The old build only ever listened on `MTU/BOARD_001/...`, so "Broadcast to
  /// All" reached nobody and assigning an exam to bench 2-6 did nothing.
  void subscribeForBoard(String? boardUid) {
    final root = AppConfig.mqttRoot;
    subscribe('$root/ALL/ADMIN');
    if (boardUid != null && boardUid.isNotEmpty) {
      subscribe('$root/$boardUid/ADMIN');
      subscribe('$root/$boardUid/status');
      subscribe('$root/$boardUid/device/status');
    }
  }

  void publish(String topic, String payload, {bool retain = false}) {
    if (!isConnected) return;
    final builder = MqttClientPayloadBuilder()..addString(payload);
    _client!.publishMessage(
      topic,
      MqttQos.atLeastOnce,
      builder.payload!,
      retain: retain,
    );
  }

  void publishJson(String topic, Object payload, {bool retain = false}) =>
      publish(topic, jsonEncode(payload), retain: retain);

  /// Moves to the broker now in [AppConfig], keeping every subscription.
  /// Does nothing when MQTT has not started or the broker did not change.
  Future<void> applyBrokerChange() async {
    final old = _client;
    if (old == null || _disposed) return;
    if (old.server == AppConfig.mqttBroker && old.port == AppConfig.mqttPort) {
      return;
    }

    _retryTimer?.cancel();
    _retryAttempt = 0;
    await _updates?.cancel();
    _updates = null;
    old.onDisconnected = null; // leaving on purpose, so no retry
    old.disconnect();

    // init() connects and then re-subscribes everything in _subscriptions.
    await init(clientIdPrefix: _clientIdPrefix);
  }

  void disconnect() {
    _disposed = true;
    _retryTimer?.cancel();
    _updates?.cancel();
    _updates = null;
    _subscriptions.clear();
    _client?.disconnect();
    _connection.add(false);
  }
}

/// A received message. Typed rather than a `Map<String, String>` so a typo in
/// a key name is a compile error instead of a silent null.
class BoardMessage {
  const BoardMessage(this.topic, this.payload);

  final String topic;
  final String payload;

  /// The board id embedded in the topic, e.g. `MTU/BOARD_001/status`.
  String? get boardUid {
    final parts = topic.split('/');
    return parts.length > 2 ? parts[1] : null;
  }

  Map<String, dynamic>? get json {
    try {
      final decoded = jsonDecode(payload);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }
}
