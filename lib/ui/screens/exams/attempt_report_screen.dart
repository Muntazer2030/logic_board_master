import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/printing/result_documents.dart';
import '../../../services/printing/result_printer.dart';
import '../../widgets/common.dart';
import '../../widgets/truth_table_view.dart';

/// One student's answers for one exam, question by question.
///
/// For circuit questions this now shows the exact rows the board tested and
/// what it measured, so a disputed mark can be checked against the hardware.
class AttemptReportScreen extends StatelessWidget {
  const AttemptReportScreen({
    super.key,
    required this.attempt,
    required this.studentName,
    this.studentId,
  });

  final Map<String, dynamic> attempt;
  final String studentName;

  /// Shown on the printed report.
  final String? studentId;

  @override
  Widget build(BuildContext context) {
    final details = ((attempt['details'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final percentage = (attempt['percentage'] as num?)?.toDouble() ?? 0;
    final passed = percentage >= 50;

    return Scaffold(
      appBar: AppBar(
        title: Text(attempt['subject']?.toString() ?? 'Report'),
        actions: [
          _PrintButton(
            onPrint: () => ResultPrinter.studentReports(
              examName: attempt['subject']?.toString() ?? 'Exam',
              reports: [
                StudentReport(
                  attempt: attempt,
                  studentName: studentName,
                  studentId: studentId ?? attempt['studentUsername']?.toString(),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Insets.md),
          children: [
            MaxWidth(
              maxWidth: 700,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    borderColor: statusColor(passed).withValues(alpha: 0.45),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                studentName,
                                style: const TextStyle(
                                  color: whiteColor,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${attempt['score']} of ${attempt['totalPossibleScore']} marks'
                                ' · ${attempt['date_taken']?.toString().split('T').first}',
                                style: const TextStyle(
                                  color: whiteColor2,
                                  fontSize: 12,
                                ),
                              ),
                              if (attempt['boardUid'] != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Bench ${attempt['boardUid']}',
                                    style: const TextStyle(
                                      color: whiteColor2,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Column(
                          children: [
                            Text(
                              '${percentage.toStringAsFixed(0)}%',
                              style: TextStyle(
                                color: statusColor(passed),
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            StatusPill(
                              label: passed ? 'Pass' : 'Fail',
                              color: statusColor(passed),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Insets.lg),
                  const SectionHeader('Answers'),
                  for (final detail in details)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Insets.md),
                      child: _AnswerCard(detail: detail),
                    ),
                  const SizedBox(height: Insets.xl),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the print dialog, with a spinner until it closes so a second tap
/// does not open another.
class _PrintButton extends StatefulWidget {
  const _PrintButton({required this.onPrint});

  final Future<void> Function() onPrint;

  @override
  State<_PrintButton> createState() => _PrintButtonState();
}

class _PrintButtonState extends State<_PrintButton> {
  bool _isPrinting = false;

  Future<void> _print() async {
    setState(() => _isPrinting = true);
    try {
      await widget.onPrint();
    } catch (error) {
      if (mounted) showSnack(context, 'Could not print: $error', isError: true);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Print report',
      icon: _isPrinting
          ? const SizedBox(
              height: 16,
              width: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.print_outlined),
      onPressed: _isPrinting ? null : _print,
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({required this.detail});

  final Map<String, dynamic> detail;

  @override
  Widget build(BuildContext context) {
    final isCorrect = detail['isCorrect'] == true;
    final isMcq = detail['questionType'] == 'MCQ';

    final truthTable = detail['truthTable'] is Map
        ? Map<String, dynamic>.from(detail['truthTable'] as Map)
        : null;
    final failure = detail['failureDetails'] is Map
        ? Map<String, dynamic>.from(detail['failureDetails'] as Map)
        : null;

    return AppCard(
      borderColor: statusColor(isCorrect).withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isCorrect ? Icons.check_circle : Icons.cancel,
                color: statusColor(isCorrect),
                size: 18,
              ),
              const SizedBox(width: Insets.sm),
              Expanded(
                child: Text(
                  'Q${detail['questionNumber']}. ${detail['questionText'] ?? ''}',
                  style: const TextStyle(
                    color: whiteColor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(width: Insets.sm),
              StatusPill(
                label: '${detail['awarded']}/${detail['gradeWeight']}',
                color: statusColor(isCorrect),
              ),
            ],
          ),
          const SizedBox(height: Insets.sm),
          InfoRow('Student answered', detail['studentAnswer']?.toString()),
          if (isMcq) InfoRow('Correct answer', detail['expectedAnswer']?.toString()),
          if (!isMcq) ...[
            InfoRow('Tries used', '${detail['attemptsUsed'] ?? 0}'),
            InfoRow(
              'Verified by',
              detail['verifiedByBoard'] == true
                  ? 'The trainer board'
                  : 'Not verified',
            ),
          ],
          if (truthTable != null && failure != null) ...[
            const SizedBox(height: Insets.md),
            TruthTableSummary(report: failure),
            const SizedBox(height: Insets.sm),
            TruthTableView(truthTable: truthTable, report: failure),
          ],
        ],
      ),
    );
  }
}
