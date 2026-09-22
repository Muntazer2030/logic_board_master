import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../widgets/common.dart';
import '../exams/attempt_report_screen.dart';
import 'student_form_screen.dart';

/// One student's full record: profile, exam history and lesson progress.
class StudentDetailScreen extends StatefulWidget {
  const StudentDetailScreen({super.key, required this.api, required this.userId});

  final Api api;
  final int userId;

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen> {
  Map<String, dynamic>? _record;
  bool _isLoading = true;
  String? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final record = await widget.api.fetchStudentRecord(widget.userId);
      if (mounted) {
        setState(() {
          _record = record;
          _isLoading = false;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => StudentFormScreen(api: widget.api, existing: _record),
      ),
    );
    if (saved == true) {
      _changed = true;
      _load();
    }
  }

  Future<void> _resetPassword() async {
    final confirmed = await confirm(
      context,
      title: 'Reset password?',
      message:
          'A new temporary password will be generated. The current one stops '
          'working immediately.',
      confirmLabel: 'Reset',
    );
    if (!confirmed) return;

    try {
      final password = await widget.api.resetStudentPassword(widget.userId);
      if (!mounted) return;
      _changed = true;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text(
            'New temporary password',
            style: TextStyle(color: whiteColor, fontSize: 18),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Shown once. The student must change it at next sign-in.',
                style: TextStyle(color: whiteColor2, fontSize: 13),
              ),
              const SizedBox(height: Insets.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Insets.md),
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: Corners.smRadius,
                  border: Border.all(color: greyColor),
                ),
                child: SelectableText(
                  password,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: password));
                showSnack(dialogContext, 'Password copied');
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  Future<void> _toggleActive() async {
    final isActive = _record?['isActive'] != false;
    final confirmed = await confirm(
      context,
      title: isActive ? 'Deactivate account?' : 'Reactivate account?',
      message: isActive
          ? 'The student will not be able to sign in. Their results are kept.'
          : 'The student will be able to sign in again.',
      confirmLabel: isActive ? 'Deactivate' : 'Reactivate',
      destructive: isActive,
    );
    if (!confirmed) return;

    try {
      await widget.api.setStudentActive(widget.userId, !isActive);
      _changed = true;
      _load();
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      title: 'Delete this account?',
      message: 'This permanently removes the student and all of their results. '
          'Deactivating instead keeps the record.',
      confirmLabel: 'Delete permanently',
      destructive: true,
    );
    if (!confirmed) return;

    try {
      await widget.api.deleteStudent(widget.userId);
      if (!mounted) return;
      Navigator.pop(context, true);
      showSnack(context, 'Account deleted');
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_record?['name']?.toString() ?? 'Student'),
          actions: [
            if (_record != null)
              PopupMenuButton<String>(
                color: surfaceHighColor,
                icon: const Icon(Icons.more_vert),
                onSelected: (value) => switch (value) {
                  'edit' => _edit(),
                  'reset' => _resetPassword(),
                  'toggle' => _toggleActive(),
                  'delete' => _delete(),
                  _ => null,
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit details'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'reset',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.key_outlined),
                      title: Text('Reset password'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'toggle',
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        _record?['isActive'] != false
                            ? Icons.person_off_outlined
                            : Icons.person_outline,
                      ),
                      title: Text(
                        _record?['isActive'] != false ? 'Deactivate' : 'Reactivate',
                      ),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.delete_outline, color: redColor),
                      title: Text('Delete', style: TextStyle(color: redColor)),
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(onRefresh: _load, child: _buildBody()),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const LoadingState();
    if (_error != null) {
      return MessageState.error(
        title: 'Could not load this student',
        message: _error,
        actionLabel: 'Try again',
        onAction: _load,
      );
    }

    final record = _record!;
    final profile = Map<String, dynamic>.from(record['profile'] as Map? ?? {});
    final exams = ((record['exam_results'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final practice = ((record['practiceRuns'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final finished =
        exams.where((e) => e['status'] != 'in_progress').toList();
    final average = finished.isEmpty
        ? 0.0
        : finished
                .map((e) => (e['percentage'] as num?)?.toDouble() ?? 0)
                .reduce((a, b) => a + b) /
            finished.length;

    return ListView(
      padding: const EdgeInsets.all(Insets.md),
      children: [
        _Header(record: record, profile: profile),
        const SizedBox(height: Insets.md),

        Row(
          children: [
            Expanded(
              child: _Stat(
                label: 'Exams',
                value: '${finished.length}',
                color: accentColor,
              ),
            ),
            const SizedBox(width: Insets.sm),
            Expanded(
              child: _Stat(
                label: 'Average',
                value: '${average.toStringAsFixed(0)}%',
                color: statusColor(average >= 50),
              ),
            ),
            const SizedBox(width: Insets.sm),
            Expanded(
              child: _Stat(
                label: 'Circuits built',
                value: '${practice.where((p) => p['success'] == true).length}',
                color: primaryColor,
              ),
            ),
          ],
        ),

        const SizedBox(height: Insets.lg),
        const SectionHeader('Academic details'),
        AppCard(
          child: Column(
            children: [
              InfoRow('Student ID', profile['studentId']?.toString(),
                  icon: Icons.badge_outlined),
              InfoRow('Department', profile['department']?.toString(),
                  icon: Icons.school_outlined),
              InfoRow('Stage', profile['stage']?.toString(),
                  icon: Icons.stairs_outlined),
              InfoRow('Section', profile['section']?.toString(),
                  icon: Icons.group_outlined),
              InfoRow('Email', profile['email']?.toString(),
                  icon: Icons.mail_outline),
              InfoRow('Phone', profile['phone']?.toString(),
                  icon: Icons.phone_outlined),
              InfoRow('Date of birth', profile['dateOfBirth']?.toString(),
                  icon: Icons.cake_outlined),
              InfoRow('Gender', profile['gender']?.toString(),
                  icon: Icons.wc_outlined),
              if (profile['notes'] != null)
                InfoRow('Notes', profile['notes']?.toString(),
                    icon: Icons.sticky_note_2_outlined),
            ],
          ),
        ),

        const SizedBox(height: Insets.lg),
        const SectionHeader('Account'),
        AppCard(
          child: Column(
            children: [
              InfoRow('Username', '@${record['username']}',
                  icon: Icons.alternate_email),
              InfoRow(
                'Status',
                record['isActive'] != false ? 'Active' : 'Deactivated',
                icon: Icons.verified_user_outlined,
              ),
              InfoRow(
                'Password',
                record['mustChangePassword'] == true
                    ? 'Temporary — not yet changed'
                    : 'Set by the student',
                icon: Icons.lock_outline,
              ),
              InfoRow('Created', record['createdAt']?.toString().split('T').first,
                  icon: Icons.event_outlined),
              InfoRow('Created by', record['createdBy']?.toString(),
                  icon: Icons.person_outline),
              InfoRow('Last sign-in',
                  record['lastLoginAt']?.toString().split('T').first,
                  icon: Icons.login_outlined),
            ],
          ),
        ),

        const SizedBox(height: Insets.lg),
        SectionHeader('Exam history', subtitle: '${exams.length} recorded'),
        if (exams.isEmpty)
          const AppCard(
            child: Text(
              'No exams taken yet.',
              style: TextStyle(color: whiteColor2, fontSize: 13),
            ),
          )
        else
          ...exams.map((exam) => Padding(
                padding: const EdgeInsets.only(bottom: Insets.sm),
                child: _ExamRow(
                  exam: exam,
                  studentName: record['name']?.toString() ?? '',
                  studentId: record['username']?.toString(),
                ),
              )),

        const SizedBox(height: Insets.lg),
        SectionHeader(
          'Lesson practice',
          subtitle: 'Most recent circuit tests on the board',
        ),
        if (practice.isEmpty)
          const AppCard(
            child: Text(
              'No lesson circuits tested yet.',
              style: TextStyle(color: whiteColor2, fontSize: 13),
            ),
          )
        else
          AppCard(
            child: Column(
              children: [
                for (final run in practice.take(10))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          run['success'] == true ? Icons.check_circle : Icons.cancel,
                          size: 16,
                          color: statusColor(run['success'] == true),
                        ),
                        const SizedBox(width: Insets.sm),
                        Expanded(
                          child: Text(
                            run['circuitName']?.toString() ?? '',
                            style: const TextStyle(color: whiteColor, fontSize: 13),
                          ),
                        ),
                        Text(
                          run['createdAt']?.toString().split('T').first ?? '',
                          style: const TextStyle(color: whiteColor2, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: Insets.xl),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.record, required this.profile});

  final Map<String, dynamic> record;
  final Map<String, dynamic> profile;

  @override
  Widget build(BuildContext context) {
    final name = record['name']?.toString() ?? '';
    final isActive = record['isActive'] != false;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((part) => part.isEmpty ? '' : part[0].toUpperCase())
        .join();

    return AppCard(
      padding: const EdgeInsets.all(Insets.lg),
      borderColor: isActive ? null : redColor.withValues(alpha: 0.4),
      child: Row(
        children: [
          Container(
            height: 60,
            width: 60,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: accentColor.withValues(alpha: 0.4)),
            ),
            child: Center(
              child: Text(
                initials.isEmpty ? '?' : initials,
                style: const TextStyle(
                  color: accentColor,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (profile['studentId'] != null) 'ID ${profile['studentId']}',
                    if (profile['department'] != null) profile['department'],
                  ].join(' · '),
                  style: const TextStyle(color: whiteColor2, fontSize: 12),
                ),
                const SizedBox(height: Insets.sm),
                Wrap(
                  spacing: Insets.sm,
                  runSpacing: Insets.xs,
                  children: [
                    StatusPill(
                      label: isActive ? 'Active' : 'Deactivated',
                      color: statusColor(isActive),
                    ),
                    if (record['mustChangePassword'] == true)
                      const StatusPill(
                        label: 'Temp password',
                        color: warningColor,
                        icon: Icons.key,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: Insets.md, horizontal: Insets.sm),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: whiteColor2, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ExamRow extends StatelessWidget {
  const _ExamRow({required this.exam, required this.studentName, this.studentId});

  final Map<String, dynamic> exam;
  final String studentName;
  final String? studentId;

  @override
  Widget build(BuildContext context) {
    final inProgress = exam['status'] == 'in_progress';
    final percentage = (exam['percentage'] as num?)?.toDouble() ?? 0;
    final passed = percentage >= 50;

    return AppCard(
      padding: const EdgeInsets.all(Insets.sm + 4),
      borderColor: inProgress
          ? warningColor.withValues(alpha: 0.4)
          : statusColor(passed).withValues(alpha: 0.3),
      onTap: inProgress
          ? null
          : () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AttemptReportScreen(
                    attempt: exam,
                    studentName: studentName,
                    studentId: studentId,
                  ),
                ),
              ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exam['subject']?.toString() ?? 'Exam',
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${exam['date_taken']?.toString().split('T').first} · '
                  '${exam['score']}/${exam['totalPossibleScore']}',
                  style: const TextStyle(color: whiteColor2, fontSize: 12),
                ),
              ],
            ),
          ),
          if (inProgress)
            const StatusPill(
              label: 'In progress',
              color: warningColor,
              icon: Icons.timer_outlined,
            )
          else ...[
            StatusPill(
              label: '${percentage.toStringAsFixed(0)}%',
              color: statusColor(passed),
            ),
            Icon(Icons.chevron_right, color: whiteColor2.withValues(alpha: 0.7)),
          ],
        ],
      ),
    );
  }
}
