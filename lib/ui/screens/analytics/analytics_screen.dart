import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../../services/csv_export.dart';
import '../../widgets/common.dart';
import '../../widgets/export_dialog.dart';

/// Class-wide picture: headline numbers, which lessons the class has actually
/// built on the hardware, and a CSV of the enrolment list.
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key, required this.api});

  final Api api;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  Map<String, dynamic>? _overview;
  Map<String, dynamic>? _mastery;
  bool _isLoading = true;
  bool _isExporting = false;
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
        widget.api.fetchOverview(),
        widget.api.fetchMastery(),
      ]);
      if (!mounted) return;
      setState(() {
        _overview = responses[0];
        _mastery = responses[1];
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

  Future<void> _exportStudents() async {
    setState(() => _isExporting = true);
    try {
      final bytes = await widget.api.downloadStudentsCsv();
      final path = await CsvExport.save(bytes, 'students.csv');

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(onRefresh: _load, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const LoadingState();
    if (_error != null) {
      return MessageState.error(
        title: 'Could not load the insights',
        message: _error,
        actionLabel: 'Try again',
        onAction: _load,
      );
    }

    final overview = _overview ?? const {};
    final chapters = ((_mastery?['chapters'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final students = ((_mastery?['students'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return ListView(
      padding: const EdgeInsets.all(Insets.md),
      children: [
        const SectionHeader('This class'),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: isWide(context) ? 4 : 2,
          crossAxisSpacing: Insets.sm,
          mainAxisSpacing: Insets.sm,
          childAspectRatio: 1.7,
          children: [
            _MetricTile(
              label: 'Students',
              value: '${overview['activeStudents'] ?? 0}',
              sub: 'of ${overview['totalStudents'] ?? 0} enrolled',
              icon: Icons.people_outline,
              color: accentColor,
            ),
            _MetricTile(
              label: 'Class average',
              value: '${overview['classAverage'] ?? 0}%',
              sub: '${overview['attemptsCompleted'] ?? 0} exams marked',
              icon: Icons.school_outlined,
              color: statusColor(((overview['classAverage'] as num?) ?? 0) >= 50),
            ),
            _MetricTile(
              label: 'Pass rate',
              value: '${overview['passRate'] ?? 0}%',
              sub: 'at 50% and above',
              icon: Icons.verified_outlined,
              color: statusColor(((overview['passRate'] as num?) ?? 0) >= 50),
            ),
            _MetricTile(
              label: 'Circuits tested',
              value: '${overview['practiceRuns'] ?? 0}',
              sub: '${overview['practiceSuccessRate'] ?? 0}% passed',
              icon: Icons.memory,
              color: primaryColor,
            ),
          ],
        ),

        if (((overview['attemptsInProgress'] as num?) ?? 0) > 0) ...[
          const SizedBox(height: Insets.md),
          AppCard(
            borderColor: warningColor.withValues(alpha: 0.4),
            child: Row(
              children: [
                const Icon(Icons.timer_outlined, color: warningColor, size: 20),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    '${overview['attemptsInProgress']} exam(s) in progress right now',
                    style: const TextStyle(color: whiteColor, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: Insets.lg),
        const SectionHeader(
          'Lesson mastery',
          subtitle: 'How much of the class has built each circuit',
        ),
        if (chapters.isEmpty)
          const AppCard(
            child: Text(
              'No lesson data yet.',
              style: TextStyle(color: whiteColor2, fontSize: 13),
            ),
          )
        else
          AppCard(
            child: Column(
              children: [
                for (final chapter in chapters)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Insets.md),
                    child: LabelledProgress(
                      value: ((chapter['completionRate'] as num?)?.toDouble() ?? 0) / 100,
                      label: '${chapter['name']} '
                          '(${chapter['completedBy']} of ${_mastery?['studentCount'] ?? 0})',
                      color: _rateColor(
                        (chapter['completionRate'] as num?)?.toDouble() ?? 0,
                      ),
                    ),
                  ),
              ],
            ),
          ),

        if (students.isNotEmpty) ...[
          const SizedBox(height: Insets.lg),
          const SectionHeader(
            'Progress by student',
            subtitle: 'Lessons verified on the trainer board',
          ),
          AppCard(
            child: Column(
              children: [
                for (final student in students)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            student['name']?.toString() ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: whiteColor, fontSize: 13),
                          ),
                        ),
                        SizedBox(
                          width: 110,
                          child: LabelledProgress(
                            value:
                                ((student['completionRate'] as num?)?.toDouble() ?? 0) /
                                    100,
                            label:
                                '${student['completedCount']}/${student['totalCount']}',
                            color: _rateColor(
                              (student['completionRate'] as num?)?.toDouble() ?? 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],

        const SizedBox(height: Insets.lg),
        OutlinedButton.icon(
          onPressed: _isExporting ? null : _exportStudents,
          icon: _isExporting
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.file_download_outlined, size: 18),
          label: const Text('Export the student list (CSV)'),
        ),
        const SizedBox(height: Insets.xl),
      ],
    );
  }

  Color _rateColor(double rate) {
    if (rate >= 70) return greenColor;
    if (rate >= 40) return warningColor;
    return redColor;
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(Insets.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: whiteColor2, fontSize: 12),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: color,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: whiteColor2, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
