import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../../services/csv_export.dart';
import '../../../services/printing/result_documents.dart';
import '../../../services/printing/result_printer.dart';
import '../../widgets/common.dart';
import '../../widgets/export_dialog.dart';
import 'attempt_report_screen.dart';

enum _Printout { gradeSheet, studentReports }

/// Results and per-question analysis for one exam, plus a CSV grade sheet
/// and printouts: the class's grade sheet, or every student's report.
class ExamResultsScreen extends StatefulWidget {
  const ExamResultsScreen({
    super.key,
    required this.api,
    required this.examId,
    required this.examName,
  });

  final Api api;
  final int examId;
  final String examName;

  @override
  State<ExamResultsScreen> createState() => _ExamResultsScreenState();
}

class _ExamResultsScreenState extends State<ExamResultsScreen> {
  List<Map<String, dynamic>> _results = const [];
  Map<String, dynamic>? _exam;
  Map<String, dynamic>? _analytics;
  bool _isLoading = true;
  bool _isExporting = false;
  bool _isPrinting = false;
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
      final responses = await Future.wait([
        widget.api.fetchExamResults(widget.examId),
        widget.api.fetchExamAnalytics(widget.examId),
      ]);
      if (!mounted) return;
      setState(() {
        _results = ((responses[0]['results'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final exam = responses[0]['exam'];
        _exam = exam is Map ? Map<String, dynamic>.from(exam) : null;
        _analytics = responses[1];
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _isExporting = true);
    try {
      final bytes = await widget.api.downloadExamCsv(widget.examId);
      final path = await CsvExport.save(
        bytes,
        CsvExport.safeFileName('${widget.examName} grades'),
      );

      if (!mounted) return;
      await showExportResult(context, path);
    } on ApiException catch (error) {
      if (mounted) showSnack(context, error.message, isError: true);
    } catch (error) {
      if (mounted) showSnack(context, 'Could not export: $error', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _print(_Printout printout) async {
    setState(() => _isPrinting = true);
    try {
      switch (printout) {
        case _Printout.gradeSheet:
          await ResultPrinter.gradeSheet(
            exam: _exam ?? {'examName': widget.examName},
            results: _results,
            analytics: _analytics,
          );
        case _Printout.studentReports:
          // Alphabetical, like the grade sheet, so the pile is easy to hand out.
          final byName = [..._results]..sort((a, b) => (a['studentName']?.toString() ?? '')
              .toLowerCase()
              .compareTo((b['studentName']?.toString() ?? '').toLowerCase()));
          await ResultPrinter.studentReports(
            examName: widget.examName,
            reports: [
              for (final result in byName)
                StudentReport(
                  attempt: result,
                  studentName: result['studentName']?.toString() ?? 'Unknown',
                  studentId: result['studentUsername']?.toString(),
                ),
            ],
          );
      }
    } catch (error) {
      if (mounted) showSnack(context, 'Could not print: $error', isError: true);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.examName),
        actions: [
          if (_isPrinting)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            PopupMenuButton<_Printout>(
              tooltip: 'Print',
              icon: const Icon(Icons.print_outlined),
              enabled: _results.isNotEmpty,
              onSelected: _print,
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _Printout.gradeSheet,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.table_chart_outlined),
                    title: Text('Grade sheet'),
                    subtitle: Text('Every student\'s mark, with a class summary'),
                  ),
                ),
                PopupMenuItem(
                  value: _Printout.studentReports,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.description_outlined),
                    title: Text('Student reports'),
                    subtitle: Text('One report per student, with their answers'),
                  ),
                ),
              ],
            ),
          IconButton(
            tooltip: 'Export grade sheet',
            icon: _isExporting
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.file_download_outlined),
            onPressed: _isExporting || _results.isEmpty ? null : _exportCsv,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(onRefresh: _load, child: _buildBody()),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const LoadingState();
    if (_error != null) {
      return MessageState.error(
        title: 'Could not load the results',
        message: _error,
        actionLabel: 'Try again',
        onAction: _load,
      );
    }
    if (_results.isEmpty) {
      return MessageState.empty(
        icon: Icons.inbox_outlined,
        title: 'No submissions yet',
        message: 'Results appear here once students have sat this exam.',
      );
    }

    final analytics = _analytics ?? const {};
    final questions = ((analytics['questions'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final histogram = ((analytics['histogram'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return ListView(
      padding: const EdgeInsets.all(Insets.md),
      children: [
        Row(
          children: [
            Expanded(
              child: _Stat(
                label: 'Submissions',
                value: '${analytics['submissions'] ?? _results.length}',
                color: accentColor,
              ),
            ),
            const SizedBox(width: Insets.sm),
            Expanded(
              child: _Stat(
                label: 'Average',
                value: '${analytics['average'] ?? 0}%',
                color: primaryColor,
              ),
            ),
            const SizedBox(width: Insets.sm),
            Expanded(
              child: _Stat(
                label: 'Pass rate',
                value: '${analytics['passRate'] ?? 0}%',
                color: statusColor(((analytics['passRate'] as num?) ?? 0) >= 50),
              ),
            ),
          ],
        ),

        if (histogram.isNotEmpty) ...[
          const SizedBox(height: Insets.lg),
          const SectionHeader('Grade distribution'),
          AppCard(child: _Histogram(bands: histogram)),
        ],

        if (questions.isNotEmpty) ...[
          const SizedBox(height: Insets.lg),
          const SectionHeader(
            'Question difficulty',
            subtitle: 'Where the class struggled',
          ),
          AppCard(
            child: Column(
              children: [
                for (final question in questions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Insets.md),
                    child: _QuestionDifficulty(question: question),
                  ),
              ],
            ),
          ),
        ],

        const SizedBox(height: Insets.lg),
        SectionHeader('Results', subtitle: '${_results.length} students'),
        for (final result in _results)
          Padding(
            padding: const EdgeInsets.only(bottom: Insets.sm),
            child: _ResultRow(result: result),
          ),
        const SizedBox(height: Insets.xl),
      ],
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

class _Histogram extends StatelessWidget {
  const _Histogram({required this.bands});

  final List<Map<String, dynamic>> bands;

  @override
  Widget build(BuildContext context) {
    final maxCount = bands
        .map((b) => (b['count'] as num?)?.toInt() ?? 0)
        .fold<int>(1, (a, b) => a > b ? a : b);

    return SizedBox(
      height: 130,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final band in bands)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      '${band['count']}',
                      style: const TextStyle(color: whiteColor2, fontSize: 10),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      height: (((band['count'] as num?)?.toInt() ?? 0) / maxCount) * 80,
                      decoration: BoxDecoration(
                        // Red at the low end, green at the top.
                        color: _bandColor(band['band']?.toString() ?? ''),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      (band['band']?.toString() ?? '').split('-').first,
                      style: const TextStyle(color: whiteColor2, fontSize: 9),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Color _bandColor(String band) {
    final low = int.tryParse(band.split('-').first) ?? 0;
    if (low >= 70) return greenColor;
    if (low >= 50) return primaryColor.withValues(alpha: 0.7);
    return redColor.withValues(alpha: 0.8);
  }
}

class _QuestionDifficulty extends StatelessWidget {
  const _QuestionDifficulty({required this.question});

  final Map<String, dynamic> question;

  @override
  Widget build(BuildContext context) {
    final rate = (question['correctRate'] as num?)?.toDouble() ?? 0;
    // Under 50% right across the class usually means the topic, or the
    // question, needs another look.
    final color = rate >= 70
        ? greenColor
        : (rate >= 40 ? warningColor : redColor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Q${question['questionNumber']}. ${question['questionText']}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: whiteColor, fontSize: 13),
              ),
            ),
            const SizedBox(width: Insets.sm),
            Text(
              '${question['correct']}/${question['answered']} correct',
              style: const TextStyle(color: whiteColor2, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LabelledProgress(
          value: rate / 100,
          label: question['questionType'] == 'MCQ'
              ? 'Multiple choice'
              : 'Circuit · avg ${question['averageBoardAttempts']} tries',
          color: color,
        ),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.result});

  final Map<String, dynamic> result;

  @override
  Widget build(BuildContext context) {
    final percentage = (result['percentage'] as num?)?.toDouble() ?? 0;
    final passed = percentage >= 50;
    final name = result['studentName']?.toString() ?? 'Unknown';

    return AppCard(
      padding: const EdgeInsets.all(Insets.sm + 4),
      borderColor: statusColor(passed).withValues(alpha: 0.3),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => AttemptReportScreen(
            attempt: result,
            studentName: name,
            studentId: result['studentUsername']?.toString(),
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
                  name,
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${result['score']}/${result['totalPossibleScore']} marks',
                  style: const TextStyle(color: whiteColor2, fontSize: 12),
                ),
              ],
            ),
          ),
          StatusPill(
            label: '${percentage.toStringAsFixed(0)}%',
            color: statusColor(passed),
          ),
          Icon(Icons.chevron_right, color: whiteColor2.withValues(alpha: 0.7)),
        ],
      ),
    );
  }
}
