import 'dart:async';

import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../../services/lab_host.dart';
import '../../widgets/common.dart';
import '../../widgets/lab_host_card.dart';
import 'board_setup_screen.dart';

/// Live view of the lab: which benches are online, who is on them, and who is
/// mid-exam right now.
class LabMonitorScreen extends StatefulWidget {
  const LabMonitorScreen({super.key, required this.api});

  final Api api;

  @override
  State<LabMonitorScreen> createState() => _LabMonitorScreenState();
}

class _LabMonitorScreenState extends State<LabMonitorScreen> {
  Timer? _poll;

  List<Map<String, dynamic>> _boards = const [];
  List<Map<String, dynamic>> _live = const [];
  bool _brokerConnected = false;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    // The board status and the countdowns change on their own, so refresh
    // without making the teacher pull down every few seconds.
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _isLoading = true);
    try {
      final responses = await Future.wait([
        widget.api.fetchBoards(),
        widget.api.fetchLiveAttempts(),
      ]);
      if (!mounted) return;
      final boardsResponse = responses[0] as Map<String, dynamic>;
      setState(() {
        _boards = ((boardsResponse['items'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _brokerConnected = boardsResponse['brokerConnected'] == true;
        _live = responses[1] as List<Map<String, dynamic>>;
        _isLoading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _addBoard() async {
    final uidController = TextEditingController();
    final nameController = TextEditingController();
    final locationController = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Register a bench',
          style: TextStyle(color: whiteColor, fontSize: 18),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: uidController,
              decoration: const InputDecoration(
                labelText: 'Board ID',
                hintText: 'BOARD_001',
                helperText: 'Printed in the board log at start-up',
              ),
            ),
            const SizedBox(height: Insets.md),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Bench #1',
              ),
            ),
            const SizedBox(height: Insets.md),
            TextField(
              controller: locationController,
              decoration: const InputDecoration(labelText: 'Location (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: whiteColor2)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Register'),
          ),
        ],
      ),
    );

    if (saved != true || uidController.text.trim().isEmpty) return;

    try {
      await widget.api.createBoard(
        uidController.text.trim(),
        nameController.text.trim().isEmpty
            ? uidController.text.trim()
            : nameController.text.trim(),
        location: locationController.text.trim().isEmpty
            ? null
            : locationController.text.trim(),
      );
      _load();
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  Future<void> _boardCommand(Map<String, dynamic> board, String command) async {
    try {
      await widget.api.sendBoardCommand(board['boardUid'] as String, command);
      if (mounted) showSnack(context, '"$command" sent to ${board['name']}');
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  Future<void> _extend(Map<String, dynamic> attempt) async {
    try {
      await widget.api.extendAttempt(attempt['id'] as int, 5);
      if (mounted) showSnack(context, '5 minutes added');
      _load(quiet: true);
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  Future<void> _forceSubmit(Map<String, dynamic> attempt) async {
    final confirmed = await confirm(
      context,
      title: 'End this exam now?',
      message: '${attempt['studentName']} will be graded on what they have '
          'answered so far.',
      confirmLabel: 'End and grade',
      destructive: true,
    );
    if (!confirmed) return;

    try {
      await widget.api.forceSubmitAttempt(attempt['id'] as int);
      if (mounted) showSnack(context, 'Exam closed');
      _load(quiet: true);
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  Future<void> _setUpBoard() async {
    final setUp = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const BoardSetupScreen()),
    );
    if (setUp == true) {
      // A new board needs a few seconds to find the lab server and announce
      // itself, so look again shortly as well as now.
      await _load();
      Future.delayed(const Duration(seconds: 8), () {
        if (mounted) _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(onRefresh: _load, child: _buildBody()),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accentColor,
        foregroundColor: backgroundColor,
        onPressed: _addBoard,
        icon: const Icon(Icons.add),
        label: const Text('Add bench'),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const LoadingState();
    if (_error != null) {
      return MessageState.error(
        title: 'Could not reach the lab',
        message: _error,
        actionLabel: 'Try again',
        onAction: _load,
      );
    }

    final online = true;//_boards.where((b) => b['isOnline'] == true).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(Insets.md, Insets.md, Insets.md, 88),
      children: [
        const LabHostCard(),
        if (LabHost.isSupported) const SizedBox(height: Insets.md),
        _BrokerBanner(connected: _brokerConnected),
        const SizedBox(height: Insets.md),

        if (_live.isNotEmpty) ...[
          SectionHeader(
            'Exams in progress',
            subtitle: '${_live.length} student${_live.length == 1 ? '' : 's'} sitting now',
          ),
          for (final attempt in _live)
            Padding(
              padding: const EdgeInsets.only(bottom: Insets.sm),
              child: _LiveAttemptCard(
                attempt: attempt,
                onExtend: () => _extend(attempt),
                onForceSubmit: () => _forceSubmit(attempt),
              ),
            ),
          const SizedBox(height: Insets.lg),
        ],

        SectionHeader(
          'Benches',
          subtitle: '$online of ${_boards.length} online',
          trailing: TextButton.icon(
            onPressed: _setUpBoard,
            icon: const Icon(Icons.bluetooth_searching, size: 18),
            label: const Text('Set up a new board'),
          ),
        ),
        if (_boards.isEmpty)
          AppCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Insets.lg),
              child: Column(
                children: [
                  const Text(
                    'No benches yet. Power a board on and set it up over '
                    'Bluetooth; it joins the list by itself.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: whiteColor2, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: Insets.md),
                  ElevatedButton.icon(
                    onPressed: _setUpBoard,
                    icon: const Icon(Icons.bluetooth_searching, size: 18),
                    label: const Text('Set up a new board'),
                  ),
                ],
              ),
            ),
          )
        else
          // Cards reflow by available width rather than a hardcoded column
          // count, so this works on a phone and a lab desktop alike.
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = (constraints.maxWidth / 260).floor().clamp(1, 4);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: Insets.sm,
                  mainAxisSpacing: Insets.sm,
                  mainAxisExtent: 186,
                ),
                itemCount: _boards.length,
                itemBuilder: (context, index) => _BoardCard(
                  board: _boards[index],
                  onCommand: (command) => _boardCommand(_boards[index], command),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _BrokerBanner extends StatelessWidget {
  const _BrokerBanner({required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(Insets.sm + 4),
      borderColor: statusColor(connected).withValues(alpha: 0.4),
      child: Row(
        children: [
          Icon(
            connected ? Icons.wifi_tethering : Icons.wifi_tethering_off,
            color: statusColor(connected),
            size: 20,
          ),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Text(
              connected
                  ? 'The server is connected to the lab broker'
                  : 'The server cannot reach the lab broker — benches will not '
                      'respond to commands',
              style: const TextStyle(color: whiteColor, fontSize: 12.5, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveAttemptCard extends StatelessWidget {
  const _LiveAttemptCard({
    required this.attempt,
    required this.onExtend,
    required this.onForceSubmit,
  });

  final Map<String, dynamic> attempt;
  final VoidCallback onExtend;
  final VoidCallback onForceSubmit;

  @override
  Widget build(BuildContext context) {
    final remaining = (attempt['remainingSeconds'] as num?)?.toInt() ?? 0;
    final overdue = attempt['isOverdue'] == true;
    final answered = (attempt['answeredCount'] as num?)?.toInt() ?? 0;
    final total = (attempt['questionCount'] as num?)?.toInt() ?? 0;

    return AppCard(
      borderColor: (overdue ? redColor : warningColor).withValues(alpha: 0.4),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      attempt['studentName']?.toString() ?? 'Unknown',
                      style: const TextStyle(
                        color: whiteColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${attempt['subject']}'
                      '${attempt['boardUid'] != null ? ' · ${attempt['boardUid']}' : ''}',
                      style: const TextStyle(color: whiteColor2, fontSize: 12),
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: overdue
                    ? 'Overdue'
                    : '${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, '0')}',
                color: overdue ? redColor : warningColor,
                icon: Icons.timer_outlined,
              ),
            ],
          ),
          const SizedBox(height: Insets.md),
          LabelledProgress(
            value: total == 0 ? 0 : answered / total,
            label: 'Answered $answered of $total',
            color: accentColor,
          ),
          const SizedBox(height: Insets.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onExtend,
                  icon: const Icon(Icons.more_time, size: 16),
                  label: const Text('+5 min'),
                ),
              ),
              const SizedBox(width: Insets.sm),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: redColor,
                    side: BorderSide(color: redColor.withValues(alpha: 0.5)),
                  ),
                  onPressed: onForceSubmit,
                  icon: const Icon(Icons.stop_circle_outlined, size: 16),
                  label: const Text('End now'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({required this.board, required this.onCommand});

  final Map<String, dynamic> board;
  final ValueChanged<String> onCommand;

  @override
  Widget build(BuildContext context) {
    final isOnline = board['isOnline'] == true;
    final student = board['currentUserName'] as String?;
    final activeExam = board['activeExam'] as String?;

    return AppCard(
      padding: const EdgeInsets.all(Insets.sm + 4),
      borderColor: statusColor(isOnline).withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              StatusPill(
                label: board['status']?.toString() ?? 'Offline',
                color: statusColor(isOnline),
              ),
              const Spacer(),
              PopupMenuButton<String>(
                color: surfaceHighColor,
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.more_horiz, color: whiteColor2, size: 18),
                enabled: isOnline,
                onSelected: onCommand,
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'identify',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.lightbulb_outline),
                      title: Text('Identify'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'self_test',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.fact_check_outlined),
                      title: Text('Self test'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'restart',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.restart_alt),
                      title: Text('Restart'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.developer_board,
                color: isOnline ? whiteColor : whiteColor2.withValues(alpha: 0.5),
                size: 22,
              ),
              const SizedBox(height: Insets.sm),
              Text(
                board['name']?.toString() ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: whiteColor,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                board['boardUid']?.toString() ?? '',
                style: const TextStyle(color: whiteColor2, fontSize: 11),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                student ?? 'Nobody seated',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: student != null ? accentColor : whiteColor2,
                  fontSize: 12.5,
                  fontWeight: student != null ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (activeExam != null)
                Text(
                  'Sitting: $activeExam',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: warningColor, fontSize: 11),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
