import 'package:flutter/material.dart';

import '../../const/colors.dart';
import 'common.dart';

/// Renders a truth table, and — once the board has reported — overlays what it
/// actually measured so a student can see exactly which row went wrong.
///
/// Before this, a failed verification was a single red line of text; the
/// student had no idea which input combination their circuit got wrong.
class TruthTableView extends StatelessWidget {
  const TruthTableView({
    super.key,
    required this.truthTable,
    this.report,
    this.maxRows,
  });

  /// `{circuitName, inputs, outputs, table, clock?, pinNote?}`
  final Map<String, dynamic> truthTable;

  /// The board's report: `{rows: [{index, inputs, expected, measured, passed}]}`
  final Map<String, dynamic>? report;

  /// Caps how many rows are drawn (used in the confirm dialog preview).
  final int? maxRows;

  List<String> get _inputs =>
      (truthTable['inputs'] as List?)?.map((e) => e.toString()).toList() ?? const [];

  List<String> get _outputs =>
      (truthTable['outputs'] as List?)?.map((e) => e.toString()).toList() ?? const [];

  List<dynamic> get _rows => (truthTable['table'] as List?) ?? const [];

  /// Board results keyed by row index, when a report is present.
  Map<int, Map<String, dynamic>> get _resultsByRow {
    final rows = report?['rows'];
    if (rows is! List) return const {};
    final map = <int, Map<String, dynamic>>{};
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (row is Map) {
        final index = row['index'] is int ? row['index'] as int : i;
        map[index] = Map<String, dynamic>.from(row);
      }
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) {
      return const Text(
        'This circuit has no truth table.',
        style: TextStyle(color: whiteColor2),
      );
    }

    final results = _resultsByRow;
    final clock = truthTable['clock']?.toString();
    final shownRows = maxRows != null && _rows.length > maxRows!
        ? _rows.take(maxRows!).toList()
        : _rows;

    final headers = <String>[
      ..._inputs.where((i) => i != clock),
      if (clock != null) 'CLK',
      ..._outputs,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (truthTable['pinNote'] != null) ...[
          _PinNote(text: truthTable['pinNote'].toString()),
          const SizedBox(height: Insets.md),
        ],
        // A 8-input encoder table is far wider than a phone; let it scroll
        // sideways on its own instead of overflowing the screen.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: MediaQuery.sizeOf(context).width - (Insets.lg * 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HeaderRow(
                  inputs: [
                    ..._inputs.where((i) => i != clock),
                    if (clock != null) 'CLK',
                  ],
                  outputs: _outputs,
                ),
                for (var i = 0; i < shownRows.length; i++)
                  _DataRow(
                    row: Map<String, dynamic>.from(shownRows[i] as Map),
                    headers: headers,
                    inputCount: headers.length - _outputs.length,
                    outputs: _outputs,
                    clock: clock,
                    result: results[i],
                  ),
              ],
            ),
          ),
        ),
        if (maxRows != null && _rows.length > maxRows!)
          Padding(
            padding: const EdgeInsets.only(top: Insets.sm),
            child: Text(
              '+ ${_rows.length - maxRows!} more rows',
              style: const TextStyle(color: whiteColor2, fontSize: 12),
            ),
          ),
        if (results.isNotEmpty) ...[
          const SizedBox(height: Insets.md),
          const _Legend(),
        ],
      ],
    );
  }
}

const double _kCellWidth = 58;

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.inputs, required this.outputs});

  final List<String> inputs;
  final List<String> outputs;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: surfaceHighColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Corners.sm)),
      ),
      child: Row(
        children: [
          for (final name in inputs)
            _Cell(child: _HeaderText(name, color: accentColor)),
          Container(width: 1, height: 34, color: greyColor),
          for (final name in outputs)
            _Cell(child: _HeaderText(name, color: primaryColor)),
          const _Cell(width: 44, child: SizedBox.shrink()),
        ],
      ),
    );
  }
}

class _HeaderText extends StatelessWidget {
  const _HeaderText(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
    );
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({
    required this.row,
    required this.headers,
    required this.inputCount,
    required this.outputs,
    required this.clock,
    this.result,
  });

  final Map<String, dynamic> row;
  final List<String> headers;
  final int inputCount;
  final List<String> outputs;
  final String? clock;
  final Map<String, dynamic>? result;

  @override
  Widget build(BuildContext context) {
    final passed = result == null ? null : result!['passed'] == true;
    final measured = result?['measured'] is Map
        ? Map<String, dynamic>.from(result!['measured'] as Map)
        : const <String, dynamic>{};

    final Color rowTint = passed == null
        ? Colors.transparent
        : (passed ? greenColor : redColor).withValues(alpha: 0.10);

    return Container(
      decoration: BoxDecoration(
        color: rowTint,
        border: Border(top: BorderSide(color: greyColor.withValues(alpha: 0.5))),
      ),
      child: Row(
        children: [
          for (var i = 0; i < inputCount; i++)
            _Cell(child: _inputCell(headers[i])),
          Container(width: 1, height: 38, color: greyColor),
          for (final name in outputs)
            _Cell(child: _outputCell(name, measured, passed)),
          _Cell(
            width: 44,
            child: passed == null
                ? const SizedBox.shrink()
                : Icon(
                    passed ? Icons.check_circle : Icons.cancel,
                    size: 17,
                    color: passed ? greenColor : redColor,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _inputCell(String name) {
    if (name == 'CLK') {
      final pulsed = row['clockPulse'] == true;
      return Icon(
        pulsed ? Icons.arrow_upward : Icons.remove,
        size: 15,
        color: pulsed ? warningColor : whiteColor2,
      );
    }
    return Text(
      '${row[name] ?? '-'}',
      style: const TextStyle(
        color: whiteColor,
        fontSize: 14,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }

  /// Shows the expected value, and when the board disagreed, what it read.
  Widget _outputCell(String name, Map<String, dynamic> measured, bool? passed) {
    final expected = row[name];
    final got = measured[name];
    final disagrees = got != null && expected is int && got != expected;

    if (!disagrees) {
      return Text(
        '${expected ?? '-'}',
        style: TextStyle(
          color: expected is String ? warningColor : whiteColor,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$expected',
          style: const TextStyle(
            color: whiteColor2,
            fontSize: 11,
            decoration: TextDecoration.lineThrough,
          ),
        ),
        Text(
          '$got',
          style: const TextStyle(
            color: redColor,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.child, this.width = _kCellWidth});

  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 38,
      child: Center(child: child),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Insets.md,
      runSpacing: Insets.sm,
      children: const [
        _LegendItem(color: greenColor, label: 'row matched'),
        _LegendItem(color: redColor, label: 'strikethrough = expected, red = measured'),
        _LegendItem(color: warningColor, label: 'X / NC / T, or a clock pulse'),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: whiteColor2, fontSize: 11)),
      ],
    );
  }
}

class _PinNote extends StatelessWidget {
  const _PinNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Insets.sm + 2),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.10),
        borderRadius: Corners.smRadius,
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.cable, size: 16, color: accentColor),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: whiteColor, fontSize: 12.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact summary line: "3 of 4 rows matched".
class TruthTableSummary extends StatelessWidget {
  const TruthTableSummary({super.key, required this.report});

  final Map<String, dynamic> report;

  @override
  Widget build(BuildContext context) {
    final total = report['totalRows'] ?? 0;
    final passed = report['passedRows'] ?? 0;
    final ok = total is int && passed is int && total > 0 && passed == total;
    final error = report['error']?.toString();

    return StatusPill(
      label: error ?? '$passed of $total rows matched',
      color: statusColor(ok),
      icon: ok ? Icons.verified : Icons.report_problem_outlined,
    );
  }
}
