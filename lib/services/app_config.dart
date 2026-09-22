import 'package:shared_preferences/shared_preferences.dart';

/// Runtime configuration.
///
/// The server address used to be a hardcoded LAN IP compiled into the app, so
/// the build stopped working the moment the lab Wi-Fi handed out a different
/// address. It is now stored on the device and editable from the login screen,
/// and can still be pinned at build time with:
///
///     flutter run --dart-define=SERVER_URL=http://192.168.1.50:5000
class AppConfig {
  static const String _keyServerUrl = 'server_url';
  static const String _keyBoardUid = 'board_uid';
  static const String _keyMqttBroker = 'mqtt_broker';
  static const String _keyMqttPort = 'mqtt_port';

  static const String _buildTimeServerUrl =
      String.fromEnvironment('SERVER_URL', defaultValue: '');
  static const String _buildTimeMqttBroker =
      String.fromEnvironment('MQTT_BROKER', defaultValue: 'broker.emqx.io');
  static const int _buildTimeMqttPort =
      int.fromEnvironment('MQTT_PORT', defaultValue: 1883);

  static const String defaultServerUrl = 'http://10.89.205.132:5000';
  static const String mqttRoot = 'MTU';

  static String _serverUrl = defaultServerUrl;
  static bool _serverWasStored = false;
  static String _mqttBroker = _buildTimeMqttBroker;
  static int _mqttPort = _buildTimeMqttPort;

  /// Base URL with no trailing slash, e.g. `http://192.168.1.50:5000`.
  static String get serverUrl => _serverUrl;

  /// False until a server address has been saved on this device. The app
  /// uses it to look for the lab host on first launch.
  static bool get hasSavedServer => _serverWasStored;

  /// The broker is learned from the lab host (beacon or `/api/lab-config`)
  /// rather than compiled in, so the apps follow the boards to a local
  /// broker. `--dart-define=MQTT_BROKER=...` is only the starting default.
  static String get mqttBroker => _mqttBroker;
  static int get mqttPort => _mqttPort;

  /// The bench this device is paired with, e.g. `BOARD_001`.
  static String? boardUid;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_keyServerUrl);
    _serverWasStored = stored?.isNotEmpty == true;
    _serverUrl = _normalise(
      _serverWasStored
          ? stored!
          : (_buildTimeServerUrl.isNotEmpty ? _buildTimeServerUrl : defaultServerUrl),
    );
    boardUid = prefs.getString(_keyBoardUid);
    _mqttBroker = prefs.getString(_keyMqttBroker) ?? _buildTimeMqttBroker;
    _mqttPort = prefs.getInt(_keyMqttPort) ?? _buildTimeMqttPort;
  }

  static Future<void> setServerUrl(String url) async {
    _serverUrl = _normalise(url);
    _serverWasStored = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyServerUrl, _serverUrl);
  }

  static Future<void> setMqttBroker(String host, int port) async {
    _mqttBroker = host;
    _mqttPort = port;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMqttBroker, host);
    await prefs.setInt(_keyMqttPort, port);
  }

  static Future<void> setBoardUid(String? uid) async {
    boardUid = uid;
    final prefs = await SharedPreferences.getInstance();
    if (uid == null || uid.isEmpty) {
      await prefs.remove(_keyBoardUid);
    } else {
      await prefs.setString(_keyBoardUid, uid);
    }
  }

  /// Accepts `192.168.1.50:5000`, `http://host/`, `host` and normalises them.
  static String _normalise(String raw) {
    var url = raw.trim();
    if (url.isEmpty) return defaultServerUrl;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  static String? validateServerUrl(String raw) {
    final url = _normalise(raw);
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) {
      return 'That does not look like a valid address';
    }
    return null;
  }
}
