import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../widgets/common.dart';
import 'exam_editor_screen.dart';
import 'exam_results_screen.dart';

/// Exams now live on the server.
///
/// They used to be kept in SharedPreferences on the teacher's own phone, so
/// reinstalling the app, or using a different device, lost every exam.
class ExamListScreen extends StatefulWidget {
  const ExamListScreen({super.key, required this.api});

  final Api api;

  @override
  State<ExamListScreen> createState() => _ExamListScreenState();
}

class _ExamListScreenState extends State<ExamListScreen> {
  List<Map<String, dynamic>> _exams = const [];
  bool _isLoading = true;
  String? _error;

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
      final exams = await widget.api.fetchExams();
      if (mounted) {
        setState(() {
          _exams = exams;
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

  Future<void> _openEditor([Map<String, dynamic>? exam]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ExamEditorScreen(api: widget.api, examId: exam?['id'] as int?),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> exam) async {
    final confirmed = await confirm(
      context,
      title: 'Delete "${exam['examName']}"?',
      message: 'If students have already taken it, the exam is archived instead '
          'so their results are kept.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed) return;

    try {
      final message = await widget.api.deleteExam(exam['id'] as int);
      if (!mounted) return;
      showSnack(context, message);
      _load();
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  Future<void> _deploy(Map<String, dynamic> exam) async {
    final confirmed = await confirm(
      context,
      title: 'Start "${exam['examName']}"?',
      message: 'Every online bench will be switched into exam mode now.',
      confirmLabel: 'Start for all benches',
    );
    if (!confirmed) return;

    try {
      final response = await widget.api.deployExam(exam['id'] as int);
      if (!mounted) return;
      final delivered = (response['delivered'] as List?)?.length ?? 0;
      showSnack(
        context,
        delivered == 0
            ? 'No benches received it — check the lab connection.'
            : response['msg']?.toString() ?? 'Exam sent',
        isError: delivered == 0,
      );
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(onRefresh: _load, child: _buildBody()),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accentColor,
        foregroundColor: backgroundColor,
        onPressed: _openEditor,
        icon: const Icon(Icons.add),
        label: const Text('New exam'),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const LoadingState();
    if (_error != null) {
      return MessageState.error(
        title: 'Could not load the exams',
        message: _error,
        actionLabel: 'Try again',
        onAction: _load,
      );
    }
    if (_exams.isEmpty) {
      return MessageState.empty(
        icon: Icons.description_outlined,
        title: 'No exams yet',
        message: 'Create an exam with multiple-choice questions, circuit-building '
            'tasks, or both.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(Insets.md, Insets.md, Insets.md, 88),
      itemCount: _exams.length,
      itemBuilder: (context, index) {
        final exam = _exams[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: Insets.sm),
          child: _ExamCard(
            exam: exam,
            onEdit: () => _openEditor(exam),
            onDelete: () => _delete(exam),
            onDeploy: () => _deploy(exam),
            onResults: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ExamResultsScreen(
                  api: widget.api,
                  examId: exam['id'] as int,
                  examName: exam['examName']?.toString() ?? 'Exam',
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({
    required this.exam,
    required this.onEdit,
    required this.onDelete,
    required this.onDeploy,
    required this.onResults,
  });

  final Map<String, dynamic> exam;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onDeploy;
  final VoidCallback onResults;

  @override
  Widget build(BuildContext context) {
    final minutes = ((exam['timeLimit'] as num?)?.toInt() ?? 0) ~/ 60;
    final isActive = exam['isActive'] != false;

    return AppCard(
      borderColor: isActive ? null : greyColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 40,
                width: 40,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: Corners.smRadius,
                ),
                child: const Icon(Icons.assignment, color: accentColor, size: 20),
              ),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exam['examName']?.toString() ?? '',
                      style: const TextStyle(
                        color: whiteColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: Insets.sm,
                      runSpacing: Insets.xs,
                      children: [
                        StatusPill(
                          label: '${exam['questionCount']} questions',
                          color: whiteColor2,
                          icon: Icons.help_outline,
                        ),
                        StatusPill(
                          label: '$minutes min',
                          color: whiteColor2,
                          icon: Icons.timer_outlined,
                        ),
                        StatusPill(
                          label: '${exam['totalGrade']} marks',
                          color: whiteColor2,
                        ),
                        if (!isActive)
                          const StatusPill(label: 'Archived', color: warningColor),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                color: surfaceHighColor,
                icon: const Icon(Icons.more_vert, color: whiteColor2, size: 20),
                onSelected: (value) => switch (value) {
                  'edit' => onEdit(),
                  'delete' => onDelete(),
                  _ => null,
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit'),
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
          const SizedBox(height: Insets.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onResults,
                  icon: const Icon(Icons.bar_chart, size: 16),
                  label: const Text('Results'),
                ),
              ),
              const SizedBox(width: Insets.sm),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isActive ? onDeploy : null,
                  icon: const Icon(Icons.podcasts, size: 16),
                  label: const Text('Start'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
