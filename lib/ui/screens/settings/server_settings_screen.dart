import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api_service.dart';
import '../../../services/app_config.dart';
import '../../../services/lab_discovery.dart';
import '../../../services/mqtt_service.dart';
import '../../widgets/common.dart';

/// Lets the lab change the server address without rebuilding the app.
///
/// The address used to be a compile-time constant pointing at one LAN IP, so
/// the app broke as soon as the router handed out a different one — a real
/// risk on presentation day.
class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key});

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  late final TextEditingController _controller =
      TextEditingController(text: AppConfig.serverUrl);

  bool _isTesting = false;
  bool _isFinding = false;
  String? _result;
  bool _resultOk = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Listens for the lab host's beacon and fills everything in from it.
  Future<void> _findLabServer() async {
    setState(() {
      _isFinding = true;
      _result = null;
    });

    final beacon = await LabDiscovery.find(timeout: const Duration(seconds: 6));
    if (!mounted) return;

    if (beacon == null) {
      setState(() {
        _isFinding = false;
        _resultOk = false;
        _result = 'No lab server answered on this network.\n\n'
            'Check that "Start Lab" is running on the lab PC, that this '
            'device is on the same Wi-Fi, and that Windows allowed Python '
            'through the firewall. You can also type the address below.';
      });
      return;
    }

    await LabDiscovery.apply(beacon);
    await MqttService().applyBrokerChange();
    _controller.text = AppConfig.serverUrl;
    if (!mounted) return;
    setState(() => _isFinding = false);
    // Confirms the server really answers, not just that it broadcasts.
    await _testAndSave();
  }

  Future<void> _testAndSave() async {
    final input = _controller.text.trim();
    final validationError = AppConfig.validateServerUrl(input);
    if (validationError != null) {
      setState(() {
        _result = validationError;
        _resultOk = false;
      });
      return;
    }

    setState(() {
      _isTesting = true;
      _result = null;
    });

    final previous = AppConfig.serverUrl;
    await AppConfig.setServerUrl(input);

    try {
      final response = await ApiService.get('/health');
      final dbOk = response is Map && response['database'] == true;
      final mqttOk = response is Map && response['mqtt'] == true;

      // The server knows which broker the boards use; follow it there.
      await LabDiscovery.refreshBrokerFromServer();
      await MqttService().applyBrokerChange();
      if (!mounted) return;

      setState(() {
        _resultOk = true;
        _result = 'Connected to ${AppConfig.serverUrl}\n'
            'Database: ${dbOk ? "ok" : "unavailable"} · '
            'Lab broker: ${mqttOk ? "connected" : "offline"}\n'
            'Boards via ${AppConfig.mqttBroker}:${AppConfig.mqttPort}';
      });
      if (mounted) showSnack(context, 'Server address saved');
    } on ApiException catch (error) {
      // Keep the working address rather than leaving the app pointed at a
      // server that does not answer.
      await AppConfig.setServerUrl(previous);
      _controller.text = previous;
      setState(() {
        _resultOk = false;
        _result = '${error.message}\n\nKept the previous address: $previous';
      });
    } finally {
      if (mounted) setState(() => _isTesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Server settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Insets.lg),
          child: MaxWidth(
            maxWidth: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Where is the class server?',
                  style: TextStyle(
                    color: whiteColor,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Insets.xs),
                const Text(
                  'On the lab Wi-Fi, "Find lab server" fills this in for you.',
                  style: TextStyle(color: whiteColor2, fontSize: 13),
                ),
                const SizedBox(height: Insets.lg),

                ElevatedButton.icon(
                  onPressed: _isFinding || _isTesting ? null : _findLabServer,
                  icon: _isFinding
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: backgroundColor,
                          ),
                        )
                      : const Icon(Icons.radar, size: 18),
                  label: Text(_isFinding ? 'Looking for the lab server...' : 'Find lab server'),
                ),
                const SizedBox(height: Insets.lg),
                const Row(
                  children: [
                    Expanded(child: Divider(color: greyColor)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: Insets.sm),
                      child: Text(
                        'or enter it by hand',
                        style: TextStyle(color: whiteColor2, fontSize: 12),
                      ),
                    ),
                    Expanded(child: Divider(color: greyColor)),
                  ],
                ),
                const SizedBox(height: Insets.lg),

                TextField(
                  controller: _controller,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Server address',
                    hintText: '192.168.1.50:5000',
                    prefixIcon: Icon(Icons.dns_outlined),
                  ),
                ),
                const SizedBox(height: Insets.md),

                OutlinedButton.icon(
                  onPressed: _isTesting || _isFinding ? null : _testAndSave,
                  icon: _isTesting
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering, size: 18),
                  label: Text(_isTesting ? 'Testing...' : 'Test and save'),
                ),

                if (_result != null) ...[
                  const SizedBox(height: Insets.md),
                  Container(
                    padding: const EdgeInsets.all(Insets.md),
                    decoration: BoxDecoration(
                      color: statusColor(_resultOk).withValues(alpha: 0.10),
                      borderRadius: Corners.smRadius,
                      border: Border.all(
                        color: statusColor(_resultOk).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          _resultOk ? Icons.check_circle_outline : Icons.error_outline,
                          color: statusColor(_resultOk),
                          size: 18,
                        ),
                        const SizedBox(width: Insets.sm),
                        Expanded(
                          child: Text(
                            _result!,
                            style: const TextStyle(
                              color: whiteColor,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: Insets.xl),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Lab connection',
                        style: TextStyle(
                          color: whiteColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: Insets.sm),
                      InfoRow('MQTT broker', AppConfig.mqttBroker),
                      InfoRow('MQTT port', '${AppConfig.mqttPort}'),
                      const InfoRow('Topic root', AppConfig.mqttRoot),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
