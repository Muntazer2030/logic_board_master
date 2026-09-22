import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:boardmaster/services/printing/result_documents.dart';

final _exam = {
  'examId': 7,
  'examName': 'Midterm: Combinational Logic',
  'questionCount': 3,
  'totalGrade': 10,
  'timeLimit': 45,
};

// A half adder the student got wrong on the last row, as the board reports it.
final _halfAdder = {
  'inputs': ['A', 'B'],
  'outputs': ['Y1', 'Y2'],
  'table': [
    {'A': 0, 'B': 0, 'Y1': 0, 'Y2': 0},
    {'A': 0, 'B': 1, 'Y1': 1, 'Y2': 0},
    {'A': 1, 'B': 0, 'Y1': 1, 'Y2': 0},
    {'A': 1, 'B': 1, 'Y1': 0, 'Y2': 1},
  ],
};
final _halfAdderReport = {
  'rows': [
    {'index': 0, 'measured': {'Y1': 0, 'Y2': 0}, 'passed': true},
    {'index': 1, 'measured': {'Y1': 1, 'Y2': 0}, 'passed': true},
    {'index': 2, 'measured': {'Y1': 1, 'Y2': 0}, 'passed': true},
    {'index': 3, 'measured': {'Y1': 1, 'Y2': 0}, 'passed': false},
  ],
};
// A clocked flip-flop, with unchanged and toggle expectations.
final _jk = {
  'inputs': ['A', 'B', 'S1'],
  'outputs': ['Y1', 'Y2'],
  'clock': 'S1',
  'table': [
    {'A': 1, 'B': 0, 'clockPulse': true, 'Y1': 1, 'Y2': 0},
    {'A': 0, 'B': 0, 'clockPulse': true, 'Y1': 'NC', 'Y2': 'NC'},
    {'A': 1, 'B': 1, 'clockPulse': true, 'Y1': 'T', 'Y2': 'T'},
  ],
};

Map<String, dynamic> _attempt(String name, String id, num score, {bool withCircuits = true}) {
  return {
    'id': id.hashCode,
    'studentName': name,
    'studentUsername': id,
    'score': score,
    'totalPossibleScore': 10,
    'percentage': score * 10,
    'boardUid': 'BOARD_00${id.length % 6 + 1}',
    'submittedAt': '2026-09-18T09:41:07.123456',
    'details': [
      {
        'questionNumber': 1,
        'questionType': 'MCQ',
        'questionText': 'Which gate outputs 1 only when all its inputs are 1?',
        'gradeWeight': 2,
        'awarded': score >= 5 ? 2 : 0,
        'isCorrect': score >= 5,
        'studentAnswer': score >= 5 ? 'AND' : 'OR',
        'expectedAnswer': 'AND',
      },
      if (withCircuits) ...[
        {
          'questionNumber': 2,
          'questionType': 'Circuit',
          'questionText': 'Wire a half adder: Y1 = A XOR B (sum), Y2 = A AND B (carry).',
          'gradeWeight': 4,
          'awarded': 0,
          'isCorrect': false,
          'studentAnswer': 'Submitted',
          'expectedAnswer': 'Circuit Verification',
          'truthTable': _halfAdder,
          'failureDetails': _halfAdderReport,
          'attemptsUsed': 3,
          'verifiedByBoard': true,
        },
        {
          'questionNumber': 3,
          'questionType': 'Circuit',
          'questionText': 'Build a JK flip-flop clocked from S1.',
          'gradeWeight': 4,
          'awarded': 0,
          'isCorrect': false,
          'studentAnswer': 'Unanswered',
          'expectedAnswer': 'Circuit Verification',
          'truthTable': _jk,
          'failureDetails': null,
          'attemptsUsed': 0,
          'verifiedByBoard': false,
        },
      ],
    ],
  };
}

final _results = [
  _attempt('Sara Ahmed', '2101', 9),
  _attempt('محمد علي حسن', '2102', 4),
  _attempt('Omar Khaled', '2103', 6.5),
  _attempt('Layla Mostafa', '2104', 10, withCircuits: false),
];

final _analytics = {
  'questions': [
    {
      'questionNumber': 1,
      'questionText': 'Which gate outputs 1 only when all its inputs are 1?',
      'questionType': 'MCQ',
      'grade': 2,
      'answered': 4,
      'correct': 3,
      'correctRate': 75.0,
    },
    {
      'questionNumber': 2,
      'questionText': 'Wire a half adder.',
      'questionType': 'Circuit',
      'grade': 4,
      'answered': 3,
      'correct': 1,
      'correctRate': 33.3,
      'averageBoardAttempts': 2.3,
    },
  ],
};

/// Keeps a copy to look at, when PRINT_PREVIEW_DIR is set.
void _keep(String name, Uint8List bytes) {
  final dir = Platform.environment['PRINT_PREVIEW_DIR'];
  if (dir != null) File('$dir/$name').writeAsBytesSync(bytes);
}

int _pageCount(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(pdf)).length;

/// Every character the PDF draws, read from its fonts' ToUnicode maps.
Set<int> _drawnCharacters(Uint8List pdf) {
  final text = latin1.decode(pdf);
  final drawn = <int>{};
  var at = 0;
  while ((at = text.indexOf('stream\n', at)) != -1) {
    final start = at + 'stream\n'.length;
    final end = text.indexOf('endstream', start);
    if (end == -1) break;
    try {
      final data = latin1.decode(zlib.decode(pdf.sublist(start, end)));
      for (final m in RegExp(r'<[0-9A-F]{4}> <([0-9A-F]{4})>').allMatches(data)) {
        drawn.add(int.parse(m[1]!, radix: 16));
      }
    } on FormatException {
      // Not a compressed stream.
    }
    at = end + 'endstream'.length;
  }
  return drawn;
}

// Arabic letters as the PDF draws them, joined to their neighbours or not.
const _meemInitial = 0xFEE3, _meemIsolated = 0xFEE1;
const _hahMedial = 0xFEA4, _hahIsolated = 0xFEA1;
const _dalFinal = 0xFEAA;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('grade sheet builds, one page for a small class', () async {
    final pdf = await buildGradeSheet(
      exam: _exam,
      results: _results,
      analytics: _analytics,
      printedAt: DateTime(2026, 9, 18, 12),
    );
    _keep('grade_sheet.pdf', pdf);
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(_pageCount(pdf), 1);
  });

  test('grade sheet runs over pages for a big class', () async {
    final many = [
      for (var i = 0; i < 90; i++) _attempt('Student number $i', '${3000 + i}', i % 11),
    ];
    final pdf = await buildGradeSheet(exam: _exam, results: many, analytics: _analytics);
    _keep('grade_sheet_long.pdf', pdf);
    expect(_pageCount(pdf), greaterThan(1));
  });

  test('an empty exam still prints a sheet', () async {
    final pdf = await buildGradeSheet(exam: _exam, results: const []);
    expect(_pageCount(pdf), 1);
  });

  test('one student report per student, each on its own page', () async {
    final pdf = await buildStudentReports(
      examName: _exam['examName'] as String,
      reports: [
        for (final r in _results)
          StudentReport(
            attempt: r,
            studentName: r['studentName'] as String,
            studentId: r['studentUsername'] as String,
          ),
      ],
      printedAt: DateTime(2026, 9, 18, 12),
    );
    _keep('student_reports.pdf', pdf);
    expect(_pageCount(pdf), greaterThanOrEqualTo(_results.length));
  });

  // Regression: with Arabic only as a fallback font, every letter printed
  // in its unjoined form ("م ح م د" instead of "محمد").
  test('Arabic names print with their letters joined', () async {
    final sheet = _drawnCharacters(await buildGradeSheet(exam: _exam, results: _results));
    expect(sheet, containsAll([_meemInitial, _hahMedial, _dalFinal]));
    expect(sheet, isNot(contains(_meemIsolated)));
    expect(sheet, isNot(contains(_hahIsolated)));

    final report = await buildStudentReports(
      examName: 'اختبار البوابات',
      reports: [
        StudentReport(
          studentName: 'محمد علي حسن',
          studentId: '2102',
          attempt: {
            'score': 2,
            'totalPossibleScore': 2,
            'percentage': 100,
            'details': [
              {
                'questionNumber': 1,
                'questionType': 'MCQ',
                // Right to left with Latin inside, and an Arabic answer
                // inside a left-to-right label.
                'questionText': 'اختر البوابة المناسبة: AND أو OR',
                'gradeWeight': 2,
                'awarded': 2,
                'isCorrect': true,
                'studentAnswer': 'بوابة AND',
                'expectedAnswer': 'بوابة AND',
              },
            ],
          },
        ),
      ],
    );
    _keep('student_report_arabic.pdf', report);
    final drawn = _drawnCharacters(report);
    expect(drawn, containsAll([_meemInitial, _hahMedial, _dalFinal]));
    expect(drawn, isNot(contains(_meemIsolated)));
    expect(drawn, isNot(contains(_hahIsolated)));
  });

  test('server times are UTC even without a zone marker', () {
    final parsed = serverTime('2026-09-18T09:41:07.123456');
    expect(parsed, isNotNull);
    expect(parsed!.toUtc().hour, 9);
    expect(serverTime('2026-09-18T09:41:07Z')!.toUtc().hour, 9);
    expect(serverTime(null), isNull);
    expect(serverTime('not a date'), isNull);
  });
}
