import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../const/colors.dart';
import '../../services/app_config.dart';
import '../../services/lab_discovery.dart';
import '../../services/lab_host.dart';
import '../../services/mqtt_service.dart';
import 'common.dart';

/// Start and stop the lab host from BoardMaster on the lab PC.
///
/// Renders nothing on phones and tablets: only Windows can run the host.
class LabHostCard extends StatefulWidget {
  const LabHostCard({super.key});

  @override
  State<LabHostCard> createState() => _LabHostCardState();
}

class _LabHostCardState extends State<LabHostCard> {
  static const _startTimeout = Duration(minutes: 3);

  /// Once per app run: switch this app to the local lab the first time one
  /// is seen, without fighting a later manual change.
  static bool _pointedAtLocalLab = false;

  Directory? _hostDir;
  bool _located = false;
  LabHostState _state = LabHostState.stopped;
  String? _message;
  Timer? _poll;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    if (!LabHost.isSupported) return;
    _init();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    final dir = await LabHost.locate();
    if (!mounted) return;
    setState(() {
      _hostDir = dir;
      _located = true;
    });
    await _refresh();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  int get _apiPort {
    final dir = _hostDir;
    if (dir == null) return 5000;
    final file = File('${dir.path}${Platform.pathSeparator}${LabHost.pidFileName}');
    if (!file.existsSync()) return 5000;
    return LabHost.parsePidFile(file.readAsStringSync())?.apiPort ?? 5000;
  }

  /// The port a lab host answers on: the one the pid file names, else the
  /// default. The file can be stale (a host killed without cleaning up), and
  /// must not hide a lab that is in fact running on the usual port.
  int _runningPort = 5000;

  Future<bool> _probe() async {
    final named = _apiPort;
    if (await LabHost.isRunning(port: named)) {
      _runningPort = named;
      return true;
    }
    if (named != 5000 && await LabHost.isRunning()) {
      _runningPort = 5000;
      return true;
    }
    return false;
  }

  Future<void> _refresh() async {
    if (_state == LabHostState.stopping) return;
    final running = await _probe();
    if (!mounted) return;

    if (running) {
      final wasRunning = _state == LabHostState.running;
      setState(() {
        _state = LabHostState.running;
        _message = null;
      });
      if (!wasRunning) await _useLocalLab();
    } else if (_state == LabHostState.starting) {
      if (DateTime.now().difference(_startedAt!) > _startTimeout) {
        setState(() {
          _state = LabHostState.stopped;
          _message = 'The lab did not start. Check the lab window for an error.';
        });
      }
    } else if (_state == LabHostState.running) {
      setState(() => _state = LabHostState.stopped);
    }
  }

  /// BoardMaster on the lab PC talks to the lab on the same PC.
  Future<void> _useLocalLab() async {
    if (_pointedAtLocalLab) return;
    _pointedAtLocalLab = true;

    final host = Uri.tryParse(AppConfig.serverUrl)?.host;
    if (host == '127.0.0.1' || host == 'localhost') return;
    await AppConfig.setServerUrl('http://127.0.0.1:$_runningPort');
    await LabDiscovery.refreshBrokerFromServer();
    await MqttService().applyBrokerChange();
    if (mounted) showSnack(context, 'Using the lab running on this PC');
  }

  Future<void> _start() async {
    final dir = _hostDir;
    if (dir == null) return;
    setState(() {
      _state = LabHostState.starting;
      _startedAt = DateTime.now();
      _message = null;
    });
    try {
      await LabHost.start(dir);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _state = LabHostState.stopped;
        _message = 'Could not open the lab window: $error';
      });
    }
  }

  Future<void> _stop() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Stop the lab?'),
        content: const Text(
          'Every student app and every board loses the server until the lab '
          'is started again. Exams in progress stop being saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep running'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: redColor),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Stop the lab'),
          ),
        ],
      ),
    );
    if (confirmed != true || _hostDir == null) return;

    setState(() => _state = LabHostState.stopping);
    final stopped = await LabHost.stop(_hostDir!);
    if (!mounted) return;
    setState(() {
      _state = LabHostState.stopped;
      _message = stopped
          ? null
          : 'This lab was not started from here. Close its window to stop it.';
    });
    await _refresh();
  }

  Future<void> _chooseFolder() async {
    final controller = TextEditingController();
    final path = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Where is the project?'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Project folder',
            hintText: r'C:\work\smart_logic_gates_board',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Use this folder'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (path == null || path.trim().isEmpty) return;

    final dir = await LabHost.remember(path);
    if (!mounted) return;
    if (dir == null) {
      showSnack(context, 'No "Start Lab.bat" in that folder', isError: true);
      return;
    }
    setState(() => _hostDir = dir);
    await _refresh();
    _poll ??= Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  Widget build(BuildContext context) {
    if (!LabHost.isSupported || !_located) return const SizedBox.shrink();

    final (Color color, String title, String? detail) = switch (_state) {
      LabHostState.running => (greenColor, 'Lab running on this PC', null),
      LabHostState.starting => (
          warningColor,
          'Starting the lab...',
          'On the first run, answer the questions in the lab window.',
        ),
      LabHostState.stopping => (warningColor, 'Stopping the lab...', null),
      LabHostState.stopped => (
          whiteColor2,
          _hostDir == null ? 'Lab host not found' : 'The lab is not running',
          _hostDir == null
              ? 'Point BoardMaster at the project folder to start the lab from here.'
              : 'Start it here so students and boards can connect.',
        ),
    };

    final Widget action = switch (_state) {
      LabHostState.running => OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: redColor),
          onPressed: _stop,
          icon: const Icon(Icons.stop_circle_outlined, size: 18),
          label: const Text('Stop lab'),
        ),
      LabHostState.starting || LabHostState.stopping => const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      LabHostState.stopped => _hostDir == null
          ? OutlinedButton.icon(
              onPressed: _chooseFolder,
              icon: const Icon(Icons.folder_open, size: 18),
              label: const Text('Choose folder'),
            )
          : ElevatedButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('Start lab'),
            ),
    };

    return AppCard(
      borderColor: color.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: Insets.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: whiteColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail,
                        style: const TextStyle(color: whiteColor2, fontSize: 12, height: 1.4),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Insets.sm),
              action,
            ],
          ),
          if (_message != null) ...[
            const SizedBox(height: Insets.sm),
            Text(
              _message!,
              style: const TextStyle(color: redColor, fontSize: 12, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}
