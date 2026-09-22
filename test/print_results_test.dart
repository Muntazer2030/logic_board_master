import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:boardmaster/services/api.dart';
import 'package:boardmaster/ui/screens/exams/attempt_report_screen.dart';
import 'package:boardmaster/ui/screens/exams/exam_results_screen.dart';

Map<String, dynamic> _attempt(int id, String name, String username, num score) => {
      'id': id,
      'studentName': name,
      'studentUsername': username,
      'subject': 'Midterm',
      'score': score,
      'totalPossibleScore': 2,
      'percentage': score * 50,
      'submittedAt': '2026-09-18T09:41:07',
      'details': [
        {
          'questionNumber': 1,
          'questionType': 'MCQ',
          'questionText': 'Which gate outputs 1 only when all its inputs are 1?',
          'gradeWeight': 2,
          'awarded': score,
          'isCorrect': score == 2,
          'studentAnswer': score == 2 ? 'AND' : 'OR',
          'expectedAnswer': 'AND',
        },
      ],
    };

/// One exam's results, without a server.
class _FakeApi extends Api {
  @override
  Future<Map<String, dynamic>> fetchExamResults(int examId) async => {
        'exam': {
          'examId': examId,
          'examName': 'Midterm',
          'questionCount': 1,
          'totalGrade': 2,
          'timeLimit': 30,
        },
        'results': [
          _attempt(1, 'Sara Ahmed', '2101', 2),
          _attempt(2, 'محمد علي حسن', '2102', 0),
        ],
      };

  @override
  Future<Map<String, dynamic>> fetchExamAnalytics(int examId) async => {
        'submissions': 2,
        'average': 50,
        'passRate': 50,
        'questions': const [],
      };
}

int _pageCount(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length;

void main() {
  const channel = MethodChannel('net.nfet.printing');
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    // No printer, so the document goes to the share sheet, where it can be read.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'printingInfo' => {'canPrint': false, 'canShare': true},
        'sharePdf' => 1,
        _ => null,
      };
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  /// Building the PDF reads the bundled fonts, which needs real time.
  Future<void> waitForShare(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 100 && !calls.any((c) => c.method == 'sharePdf'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
  }

  Future<MethodCall> printFromMenu(WidgetTester tester, String choice) async {
    await tester.pumpWidget(MaterialApp(
      home: ExamResultsScreen(api: _FakeApi(), examId: 7, examName: 'Midterm'),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Print'));
    await tester.pumpAndSettle();
    expect(find.text('Grade sheet'), findsOneWidget);
    expect(find.text('Student reports'), findsOneWidget);

    await tester.tap(find.text(choice));
    await waitForShare(tester);
    return calls.singleWhere((c) => c.method == 'sharePdf');
  }

  testWidgets('prints the grade sheet from the results screen', (tester) async {
    final shared = await printFromMenu(tester, 'Grade sheet');

    expect(shared.arguments['name'], 'Midterm grade sheet.pdf');
    final pdf = shared.arguments['doc'] as Uint8List;
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(_pageCount(pdf), 1);
    expect(find.textContaining('Could not print'), findsNothing);
  });

  testWidgets('prints a report for every student', (tester) async {
    final shared = await printFromMenu(tester, 'Student reports');

    expect(shared.arguments['name'], 'Midterm reports.pdf');
    expect(_pageCount(shared.arguments['doc'] as Uint8List), 2);
    expect(find.textContaining('Could not print'), findsNothing);
  });

  testWidgets('prints one student\'s report from their attempt', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AttemptReportScreen(
        attempt: _attempt(1, 'Sara Ahmed', '2101', 2),
        studentName: 'Sara Ahmed',
      ),
    ));
    await tester.tap(find.byTooltip('Print report'));
    await waitForShare(tester);

    final shared = calls.singleWhere((c) => c.method == 'sharePdf');
    expect(shared.arguments['name'], 'Midterm - Sara Ahmed.pdf');
    expect(_pageCount(shared.arguments['doc'] as Uint8List), 1);
  });
}
