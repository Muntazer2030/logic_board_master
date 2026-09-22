import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/ui/widgets/common.dart';
import 'package:boardmaster/ui/widgets/truth_table_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: buildDarkTheme(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

const _halfAdder = {
  'circuitName': 'Half Adder',
  'inputs': ['A', 'B'],
  'outputs': ['Y1', 'Y2'],
  'pinNote': 'A, B are the addends. Y1 = Sum, Y2 = Carry.',
  'table': [
    {'A': 0, 'B': 0, 'Y1': 0, 'Y2': 0},
    {'A': 0, 'B': 1, 'Y1': 1, 'Y2': 0},
    {'A': 1, 'B': 0, 'Y1': 1, 'Y2': 0},
    {'A': 1, 'B': 1, 'Y1': 0, 'Y2': 1},
  ],
};

void main() {
  group('TruthTableView', () {
    testWidgets('renders every port column and the wiring note', (tester) async {
      await tester.pumpWidget(_wrap(const TruthTableView(truthTable: _halfAdder)));

      for (final port in ['A', 'B', 'Y1', 'Y2']) {
        expect(find.text(port), findsWidgets, reason: 'missing column $port');
      }
      expect(find.textContaining('Y1 = Sum'), findsOneWidget);
    });

    testWidgets('shows no pass/fail marks before the board has reported',
        (tester) async {
      await tester.pumpWidget(_wrap(const TruthTableView(truthTable: _halfAdder)));

      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.cancel), findsNothing);
    });

    testWidgets('marks the failing row and shows the measured value',
        (tester) async {
      // The board says row 3 came back wrong: expected Y1=0,Y2=1 but read 1,0.
      const report = {
        'totalRows': 4,
        'passedRows': 3,
        'rows': [
          {'index': 0, 'expected': {'Y1': 0, 'Y2': 0}, 'measured': {'Y1': 0, 'Y2': 0}, 'passed': true},
          {'index': 1, 'expected': {'Y1': 1, 'Y2': 0}, 'measured': {'Y1': 1, 'Y2': 0}, 'passed': true},
          {'index': 2, 'expected': {'Y1': 1, 'Y2': 0}, 'measured': {'Y1': 1, 'Y2': 0}, 'passed': true},
          {'index': 3, 'expected': {'Y1': 0, 'Y2': 1}, 'measured': {'Y1': 1, 'Y2': 0}, 'passed': false},
        ],
      };

      await tester.pumpWidget(
        _wrap(const TruthTableView(truthTable: _halfAdder, report: report)),
      );

      expect(find.byIcon(Icons.check_circle), findsNWidgets(3));
      expect(find.byIcon(Icons.cancel), findsOneWidget);

      // The expected value is struck through where the measurement disagreed.
      final struck = tester
          .widgetList<Text>(find.byType(Text))
          .where((t) => t.style?.decoration == TextDecoration.lineThrough);
      expect(struck, isNotEmpty,
          reason: 'a mismatched cell should strike through the expected value');
    });

    testWidgets('renders symbolic expectations (X / NC / T) without crashing',
        (tester) async {
      const sequential = {
        'circuitName': 'D Flip-Flop',
        'inputs': ['A', 'S1'],
        'outputs': ['Y1', 'Y2'],
        'clock': 'S1',
        'table': [
          {'A': 0, 'clockPulse': true, 'Y1': 0, 'Y2': 1},
          {'A': 0, 'clockPulse': false, 'Y1': 'NC', 'Y2': 'NC'},
          {'A': 1, 'clockPulse': true, 'Y1': 'T', 'Y2': 'X'},
        ],
      };

      await tester.pumpWidget(_wrap(const TruthTableView(truthTable: sequential)));

      expect(find.text('NC'), findsNWidgets(2));
      expect(find.text('T'), findsOneWidget);
      expect(find.text('X'), findsOneWidget);
      // The clock column replaces the raw port name.
      expect(find.text('CLK'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('handles an empty table instead of throwing', (tester) async {
      await tester.pumpWidget(
        _wrap(const TruthTableView(truthTable: {'inputs': [], 'outputs': [], 'table': []})),
      );
      expect(find.textContaining('no truth table'), findsOneWidget);
    });
  });

  group('TruthTableSummary', () {
    testWidgets('reads as a pass when every row matched', (tester) async {
      await tester.pumpWidget(
        _wrap(const TruthTableSummary(
          report: {'totalRows': 4, 'passedRows': 4},
        )),
      );
      expect(find.text('4 of 4 rows matched'), findsOneWidget);
      expect(find.byIcon(Icons.verified), findsOneWidget);
    });

    testWidgets('surfaces a board error message instead of a row count',
        (tester) async {
      await tester.pumpWidget(
        _wrap(const TruthTableSummary(
          report: {'totalRows': 0, 'passedRows': 0, 'error': 'Output Y1 is high'},
        )),
      );
      expect(find.text('Output Y1 is high'), findsOneWidget);
    });
  });

  group('shared widgets', () {
    testWidgets('InfoRow shows a dash for a missing value', (tester) async {
      await tester.pumpWidget(_wrap(const InfoRow('Department', null)));
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('MessageState offers a retry action', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(_wrap(
        MessageState.error(
          title: 'Could not load',
          message: 'The server is unreachable',
          actionLabel: 'Try again',
          onAction: () => tapped++,
        ),
      ));

      expect(find.text('Could not load'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(tapped, 1);
    });

    testWidgets('LabelledProgress clamps an out-of-range value', (tester) async {
      await tester.pumpWidget(
        _wrap(const LabelledProgress(value: 1.8, label: 'Done')),
      );
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 1.0);
      expect(tester.takeException(), isNull);
    });
  });
}
