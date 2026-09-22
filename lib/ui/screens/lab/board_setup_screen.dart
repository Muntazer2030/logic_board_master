import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' show BluetoothAdapterState;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../const/colors.dart';
import '../../../services/lab_discovery.dart';
import '../../../services/provisioning/ble_transport.dart';
import '../../../services/provisioning/esp_provisioning.dart';
import '../../widgets/common.dart';

/// Sets up a fresh trainer board over Bluetooth: Wi-Fi, bench id and the
/// lab's broker, so a board goes from the box to the Lab list without a
/// laptop or a serial cable.
///
/// Returns `true` when a board was set up, so the Lab list can refresh.
class BoardSetupScreen extends StatefulWidget {
  const BoardSetupScreen({super.key, this.debugBoard});

  /// Opens straight on the form for this board. Tests only: the real flow
  /// gets its board from a Bluetooth scan.
  @visibleForTesting
  final UnprovisionedBoard? debugBoard;

  @override
  State<BoardSetupScreen> createState() => _BoardSetupScreenState();
}

enum _Phase { starting, unsupported, bluetoothOff, scanning, form, working, done }

class _BoardSetupScreenState extends State<BoardSetupScreen> {
  static const _keyLastSsid = 'provision_last_ssid';
  static const defaultPop = 'logic123';

  /// Kept in memory only, never written to disk, so setting up a row of
  /// benches does not mean typing the Wi-Fi password six times.
  static String _sessionPassword = '';

  static const _steps = [
    'Connecting to the board',
    'Securing the connection',
    'Sending the lab settings',
    'Sending the Wi-Fi details',
    'Waiting for the board to join the Wi-Fi',
  ];

  final _formKey = GlobalKey<FormState>();
  final _benchId = TextEditingController();
  final _ssid = TextEditingController();
  final _password = TextEditingController(text: _sessionPassword);
  final _pop = TextEditingController(text: defaultPop);

  _Phase _phase = _Phase.starting;
  StreamSubscription<BluetoothAdapterState>? _adapter;
  StreamSubscription<List<UnprovisionedBoard>>? _scan;
  List<UnprovisionedBoard> _boards = const [];
  bool _isScanning = false;
  UnprovisionedBoard? _selected;
  bool _showPassword = false;

  int _step = 0;
  String? _error;
  String? _joinedIp;
  String? _labHost;
  bool _anySetUp = false;

  @override
  void initState() {
    super.initState();
    final debugBoard = widget.debugBoard;
    if (debugBoard != null) {
      _selected = debugBoard;
      _benchId.text = debugBoard.benchId;
      _phase = _Phase.form;
    } else {
      _start();
    }
    SharedPreferences.getInstance().then((prefs) {
      final last = prefs.getString(_keyLastSsid);
      if (last != null && _ssid.text.isEmpty && mounted) _ssid.text = last;
    });
  }

  @override
  void dispose() {
    _adapter?.cancel();
    _scan?.cancel();
    _benchId.dispose();
    _ssid.dispose();
    _password.dispose();
    _pop.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // Bluetooth and scanning
  // ------------------------------------------------------------------
  Future<void> _start() async {
    if (!await BleProvisioning.isSupported) {
      if (mounted) setState(() => _phase = _Phase.unsupported);
      return;
    }
    _adapter = BleProvisioning.adapterState.listen((state) {
      if (!mounted) return;
      if (state == BluetoothAdapterState.on) {
        if (_phase == _Phase.starting || _phase == _Phase.bluetoothOff) _startScan();
      } else if (state == BluetoothAdapterState.off ||
          state == BluetoothAdapterState.unauthorized) {
        _scan?.cancel();
        if (_phase != _Phase.working) setState(() => _phase = _Phase.bluetoothOff);
      }
    });
  }

  void _startScan() {
    _scan?.cancel();
    setState(() {
      _phase = _Phase.scanning;
      _isScanning = true;
      _boards = const [];
      _error = null;
    });
    _scan = BleProvisioning.scan().listen(
      (boards) {
        if (mounted) setState(() => _boards = boards);
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _isScanning = false;
          _error = _friendly(error);
        });
      },
      onDone: () {
        if (mounted) setState(() => _isScanning = false);
      },
    );
  }

  void _select(UnprovisionedBoard board) {
    _scan?.cancel();
    setState(() {
      _selected = board;
      _benchId.text = board.benchId;
      _phase = _Phase.form;
      _error = null;
    });
  }

  // ------------------------------------------------------------------
  // Provisioning
  // ------------------------------------------------------------------
  Future<void> _provision() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final board = _selected!;
    final benchId = _benchId.text.trim().toUpperCase();
    final ssid = _ssid.text.trim();
    _sessionPassword = _password.text;

    setState(() {
      _phase = _Phase.working;
      _step = 0;
      _error = null;
    });

    BleTransport? transport;
    try {
      transport = await BleProvisioning.connect(board);
      _advance(1);

      final session = EspProvisioningSession(
        transport,
        proofOfPossession: _pop.text.trim(),
      );
      await session.establish();
      _advance(2);

      if (transport.hasEndpoint('lab-config')) {
        // The board finds the lab PC by itself through the beacon; this is
        // the fallback for a network that blocks broadcasts. Never this
        // app's own loopback address, which to a board means itself.
        final broker = await LabDiscovery.brokerForBoards();
        _labHost = broker?.host;
        final reply = await session.sendLabConfig({
          'id': benchId,
          if (broker != null) 'broker': broker.host,
          if (broker != null) 'port': broker.port,
        });
        if (reply['status'] == 'bad_id') {
          throw ProvisioningException(
            'The board refused the bench ID "$benchId". '
            'Use letters, digits, _ or - only.',
          );
        }
      }
      _advance(3);

      await session.setWifi(ssid, _password.text);
      await session.applyWifi();
      _advance(4);

      final status = await session.waitForWifi(timeout: const Duration(seconds: 45));
      if (status.state != WifiState.connected) {
        throw ProvisioningException(status.failure ?? 'The board could not join the Wi-Fi.');
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyLastSsid, ssid);
      _anySetUp = true;
      if (!mounted) return;
      setState(() {
        _joinedIp = status.ipAddress;
        _phase = _Phase.done;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _friendly(error);
        _phase = _Phase.form;
      });
    } finally {
      // After success the board shuts Bluetooth down itself, so a failure
      // to disconnect here is expected and harmless.
      try {
        await transport?.close();
      } catch (_) {}
    }
  }

  void _advance(int step) {
    if (mounted) setState(() => _step = step);
  }

  String _friendly(Object error) {
    if (error is ProvisioningException) return error.message;
    final text = error.toString().toLowerCase();
    if (text.contains('timeout') || text.contains('timed out')) {
      return 'The board did not answer. Move closer to it and try again.';
    }
    if (text.contains('permission')) {
      return 'BoardMaster needs the Nearby devices (Bluetooth) permission. '
          'Allow it in the phone\'s app settings.';
    }
    if (text.contains('disconnect')) {
      return 'The board dropped the Bluetooth connection. Power-cycle it and try again.';
    }
    return 'Something went wrong talking to the board: $error';
  }

  // ------------------------------------------------------------------
  // UI
  // ------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase != _Phase.working,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _phase == _Phase.working) {
          showSnack(context, 'Wait for this board to finish first');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Set up a new board'),
          leading: _phase == _Phase.working
              ? null
              : BackButton(onPressed: () => Navigator.pop(context, _anySetUp)),
        ),
        body: SafeArea(child: _buildPhase()),
      ),
    );
  }

  Widget _buildPhase() {
    switch (_phase) {
      case _Phase.starting:
        return const LoadingState();
      case _Phase.unsupported:
        return const MessageState(
          icon: Icons.bluetooth_disabled,
          title: 'Bluetooth is not available',
          message: 'This device cannot set up boards. Use a phone or tablet with '
              'Bluetooth, or the serial console described in the firmware README.',
        );
      case _Phase.bluetoothOff:
        return MessageState(
          icon: Icons.bluetooth_disabled,
          title: 'Bluetooth is off',
          message: 'Boards are set up over Bluetooth. Turn it on to look for them.',
          actionLabel: 'Turn on Bluetooth',
          onAction: () async {
            if (!await BleProvisioning.turnOn() && mounted) {
              showSnack(context, 'Turn Bluetooth on in the phone\'s settings');
            }
          },
        );
      case _Phase.scanning:
        return _buildScan();
      case _Phase.form:
        return _buildForm();
      case _Phase.working:
        return _buildWorking();
      case _Phase.done:
        return _buildDone();
    }
  }

  Widget _buildScan() {
    return ListView(
      padding: const EdgeInsets.all(Insets.md),
      children: [
        MaxWidth(
          maxWidth: 560,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Hint(
                icon: Icons.power_settings_new,
                text: 'Power the board on. A board that is not on Wi-Fi yet '
                    'shows up here as LOGIC_ followed by its bench ID.',
              ),
              const SizedBox(height: Insets.md),
              SectionHeader(
                'Boards nearby',
                subtitle: _isScanning
                    ? 'Looking...'
                    : '${_boards.length} found',
                trailing: _isScanning
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : TextButton.icon(
                        onPressed: _startScan,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Scan again'),
                      ),
              ),
              if (_error != null) ...[
                _ErrorBox(_error!),
                const SizedBox(height: Insets.sm),
              ],
              if (_boards.isEmpty && !_isScanning)
                const AppCard(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: Insets.md),
                    child: Text(
                      'No boards waiting to be set up. A board already on '
                      'Wi-Fi stops advertising; to set one up again, type '
                      '"provision ble" on its serial console.',
                      style: TextStyle(color: whiteColor2, fontSize: 13, height: 1.4),
                    ),
                  ),
                ),
              for (final board in _boards)
                Padding(
                  padding: const EdgeInsets.only(bottom: Insets.sm),
                  child: AppCard(
                    onTap: () => _select(board),
                    child: Row(
                      children: [
                        const Icon(Icons.developer_board, color: primaryColor),
                        const SizedBox(width: Insets.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                board.benchId,
                                style: const TextStyle(
                                  color: whiteColor,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                board.name,
                                style: const TextStyle(color: whiteColor2, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        _SignalBars(board.bars),
                        const SizedBox(width: Insets.sm),
                        const Icon(Icons.chevron_right, color: whiteColor2),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildForm() {
    final board = _selected!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Insets.md),
      child: MaxWidth(
        maxWidth: 480,
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                child: Row(
                  children: [
                    const Icon(Icons.developer_board, color: primaryColor),
                    const SizedBox(width: Insets.md),
                    Expanded(
                      child: Text(
                        board.name,
                        style: const TextStyle(
                          color: whiteColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _startScan,
                      child: const Text('Change'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Insets.md),
              if (_error != null) ...[
                _ErrorBox(_error!),
                const SizedBox(height: Insets.md),
              ],
              TextFormField(
                controller: _benchId,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Bench ID',
                  hintText: 'BOARD_003',
                  helperText: 'How this board appears in the Lab list',
                  prefixIcon: Icon(Icons.label_outline),
                ),
                validator: (value) {
                  final id = (value ?? '').trim();
                  if (id.isEmpty) return 'Give the bench an ID';
                  // LOGIC_ + id is the board's Bluetooth name, capped at 29.
                  if (id.length > 23) return 'At most 23 characters';
                  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) {
                    return 'Letters, digits, _ and - only';
                  }
                  return null;
                },
              ),
              const SizedBox(height: Insets.md),
              TextFormField(
                controller: _ssid,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Wi-Fi name',
                  helperText: 'The lab network. Boards only use 2.4 GHz Wi-Fi.',
                  prefixIcon: Icon(Icons.wifi),
                ),
                validator: (value) {
                  final ssid = (value ?? '').trim();
                  if (ssid.isEmpty) return 'Enter the Wi-Fi name';
                  if (ssid.length > 32) return 'Wi-Fi names are at most 32 characters';
                  return null;
                },
              ),
              const SizedBox(height: Insets.md),
              TextFormField(
                controller: _password,
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Wi-Fi password',
                  helperText: 'Leave empty for an open network',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _showPassword ? 'Hide password' : 'Show password',
                    icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _showPassword = !_showPassword),
                  ),
                ),
                validator: (value) {
                  final length = (value ?? '').length;
                  if (length > 0 && length < 8) {
                    return 'Wi-Fi passwords are at least 8 characters';
                  }
                  if (length > 63) return 'At most 63 characters';
                  return null;
                },
              ),
              const SizedBox(height: Insets.sm),
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text(
                    'Advanced',
                    style: TextStyle(color: whiteColor2, fontSize: 13),
                  ),
                  children: [
                    TextFormField(
                      controller: _pop,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Proof of possession (PoP)',
                        helperText: 'Set in the firmware; logic123 unless you changed it',
                        prefixIcon: Icon(Icons.key_outlined),
                      ),
                      validator: (value) =>
                          (value ?? '').trim().isEmpty ? 'Enter the PoP code' : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Insets.lg),
              ElevatedButton.icon(
                onPressed: _provision,
                icon: const Icon(Icons.send_to_mobile, size: 18),
                label: const Text('Set up board'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorking() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Insets.lg),
        child: MaxWidth(
          maxWidth: 420,
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Setting up ${_benchId.text.trim().toUpperCase()}',
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Insets.xs),
                const Text(
                  'Keep the phone near the board.',
                  style: TextStyle(color: whiteColor2, fontSize: 13),
                ),
                const SizedBox(height: Insets.md),
                for (var i = 0; i < _steps.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: i < _step
                              ? const Icon(Icons.check_circle, color: primaryColor, size: 20)
                              : i == _step
                                  ? const Padding(
                                      padding: EdgeInsets.all(2),
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(
                                      Icons.radio_button_unchecked,
                                      color: greyColor,
                                      size: 20,
                                    ),
                        ),
                        const SizedBox(width: Insets.sm),
                        Expanded(
                          child: Text(
                            _steps[i],
                            style: TextStyle(
                              color: i <= _step ? whiteColor : whiteColor2,
                              fontSize: 14,
                            ),
                          ),
                        ),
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

  Widget _buildDone() {
    final id = _benchId.text.trim().toUpperCase();
    final joined = _joinedIp;
    final lab = _labHost;
    // The board joined a Wi-Fi, but not necessarily the lab PC's network: a
    // 5 GHz PC network and a 2.4 GHz board network are often different ones.
    final elsewhere = joined != null &&
        lab != null &&
        LabDiscovery.looksLikeSameNetwork(joined, lab) == false;

    if (elsewhere) {
      return MessageState(
        icon: Icons.warning_amber_rounded,
        title: '$id is on the Wi-Fi, but not the lab\'s network',
        message: 'The board joined as $joined, but the lab PC is at $lab. '
            'Those look like different networks, so the board will not reach '
            'the lab. Set it up again with the Wi-Fi the PC uses (its 2.4 GHz '
            'name: boards cannot join 5 GHz), or move the PC to the board\'s '
            'network.',
        actionLabel: 'Set it up again',
        onAction: _startScan,
      );
    }

    return MessageState(
      icon: Icons.check_circle_outline,
      title: '$id is on the Wi-Fi',
      message: '${joined != null ? 'It joined as $joined. ' : ''}'
          'It will appear in the Lab list within a few seconds, once it '
          'finds the lab server.',
      actionLabel: 'Set up another board',
      onAction: () {
        setState(() {
          _selected = null;
          _joinedIp = null;
        });
        _startScan();
      },
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Insets.md),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.08),
        borderRadius: Corners.smRadius,
        border: Border.all(color: accentColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accentColor, size: 18),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: whiteColor, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Insets.md),
      decoration: BoxDecoration(
        color: redColor.withValues(alpha: 0.10),
        borderRadius: Corners.smRadius,
        border: Border.all(color: redColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: redColor, size: 18),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: whiteColor, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Signal strength as four small bars.
class _SignalBars extends StatelessWidget {
  const _SignalBars(this.bars);

  final int bars;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Signal $bars of 4',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++)
            Container(
              width: 4,
              height: 6.0 + i * 4,
              margin: const EdgeInsets.only(left: 2),
              decoration: BoxDecoration(
                color: i < bars ? primaryColor : greyColor,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
        ],
      ),
    );
  }
}
