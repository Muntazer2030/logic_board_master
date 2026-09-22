import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
// The pdf package's own Arabic shaping; it is not exported. The version is
// pinned in pubspec.lock and test/result_documents_test.dart checks the result.
// ignore: implementation_imports
import 'package:pdf/src/pdf/font/arabic.dart' as arabic;
import 'package:pdf/widgets.dart' as pw;

/// Printable results: an exam's grade sheet, and students' exam reports.
///
/// Built as PDF so the same document goes to a printer, "Save as PDF" or a
/// share sheet. Plain black on white with the pass/fail result written out,
/// so nothing depends on a colour printer.

/// Pass mark used throughout the app.
const double passMark = 50;

/// One student's attempt, as the report needs it.
class StudentReport {
  const StudentReport({
    required this.attempt,
    required this.studentName,
    this.studentId,
  });

  /// An attempt from `/exams/<id>/results`, with `details`.
  final Map<String, dynamic> attempt;
  final String studentName;
  final String? studentId;
}

// ---------------------------------------------------------------------------
// Fonts
// ---------------------------------------------------------------------------

/// PDF fonts are embedded, not taken from the device. The built-in PDF
/// fonts only cover basic Latin, so Noto Sans and Noto Sans Arabic are
/// bundled (assets/fonts, SIL Open Font License).
///
/// Arabic runs are given the Arabic font directly by [_text]. Leaving them
/// to the theme's font fallback is not enough: the pdf package draws each
/// fallback character on its own, so Arabic letters print unjoined.
class ReportFonts {
  static pw.ThemeData? _theme;
  static pw.Font? _arabic;
  static pw.Font? _arabicBold;

  static Future<pw.ThemeData> theme() async {
    final cached = _theme;
    if (cached != null) return cached;

    Future<pw.Font> load(String file) async =>
        pw.Font.ttf(await rootBundle.load('assets/fonts/$file'));

    final arabic = _arabic = await load('NotoSansArabic-Regular.ttf');
    final arabicBold = _arabicBold = await load('NotoSansArabic-Bold.ttf');
    final theme = pw.ThemeData.withFont(
      base: await load('NotoSans-Regular.ttf'),
      bold: await load('NotoSans-Bold.ttf'),
      // Only for stray characters that _text does not route to a font.
      fontFallback: [arabic, arabicBold],
    );
    return _theme = theme;
  }
}

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------
const _arabicLetters = '\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF';
const _latinLetters = 'A-Za-z0-9\u00C0-\u024F';
final _arabic = RegExp('[$_arabicLetters]');
final _firstLetter = RegExp('[A-Za-z\u00C0-\u024F$_arabicLetters]');

/// Arabic runs, Latin runs, and the spaces and punctuation between them,
/// each on their own: "اختر: AND أو OR" is "اختر", ":", " ", "AND", " ",
/// "أو", " ", "OR". Punctuation between the two scripts follows the text's
/// direction, so the colon stays with "اختر" rather than with "AND".
final _runs = RegExp('[$_arabicLetters]+(?:\\s+[$_arabicLetters]+)*'
    '|[$_latinLetters](?:[^$_arabicLetters]*[$_latinLetters])?'
    '|\\s+'
    '|[^\\s$_arabicLetters$_latinLetters]+');

/// Text reads right to left when it starts with Arabic, e.g. a name like
/// "محمد علي", and left to right when it starts with Latin, even with
/// Arabic after it ("Answer given: ...").
bool _startsRtl(String text) {
  final first = _firstLetter.firstMatch(text)?[0];
  return first != null && _arabic.hasMatch(first);
}

/// An Arabic run laid out for left-to-right text: letters joined and
/// reversed, words in reverse order. In right-to-left text the pdf package
/// does this itself.
String _visualArabic(String run) =>
    arabic.convert(run.replaceAll(RegExp(r'\s+'), ' ')).split(' ').reversed.join(' ');

pw.Widget _text(
  String text, {
  double size = 9,
  bool bold = false,
  PdfColor? color,
  pw.TextAlign? align,
}) {
  final style = pw.TextStyle(
    fontSize: size,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    color: color,
  );
  final arabicFont = ReportFonts._arabic;
  if (arabicFont == null || !_arabic.hasMatch(text)) {
    return pw.Text(text, textAlign: align, style: style);
  }

  // Each line takes its own direction.
  final lines = text.split('\n');
  if (lines.length > 1) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        for (final line in lines) _text(line, size: size, bold: bold, color: color, align: align),
      ],
    );
  }

  final rtl = _startsRtl(text);
  final arabicStyle = pw.TextStyle(fontNormal: arabicFont, fontBold: ReportFonts._arabicBold);
  return pw.RichText(
    textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    textAlign: align,
    text: pw.TextSpan(
      style: style,
      children: [
        for (final run in _runs.allMatches(text).map((m) => m[0]!))
          _arabic.hasMatch(run)
              ? pw.TextSpan(text: rtl ? run : _visualArabic(run), style: arabicStyle)
              : pw.TextSpan(text: run),
      ],
    ),
  );
}

/// The server stores UTC without saying so; show it in local time.
DateTime? serverTime(Object? value) {
  if (value is! String || value.isEmpty) return null;
  final hasZone = RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(value);
  return DateTime.tryParse(hasZone ? value : '${value}Z')?.toLocal();
}

final _stamp = DateFormat('d MMM yyyy, HH:mm');
String _when(Object? value) {
  final time = serverTime(value);
  return time == null ? '-' : _stamp.format(time);
}

double _percentage(Map<String, dynamic> attempt) =>
    (attempt['percentage'] as num?)?.toDouble() ?? 0;

String _percent(num value) =>
    value == value.roundToDouble() ? '${value.round()}%' : '${value.toStringAsFixed(1)}%';

String _marks(Object? value) {
  if (value is num) {
    return value == value.roundToDouble() ? '${value.round()}' : value.toStringAsFixed(1);
  }
  return '${value ?? 0}';
}

const _grey = PdfColor.fromInt(0xFF6B7280);
const _rule = PdfColor.fromInt(0xFFD1D5DB);
const _shade = PdfColor.fromInt(0xFFF3F4F6);

/// [label] parts are drawn separately, so an Arabic student name does not
/// turn the whole footer right to left.
pw.Widget _footer(pw.Context context, List<String> label) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 12),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _rule, width: 0.5)),
      ),
      child: pw.Row(
        children: [
          for (var i = 0; i < label.length; i++) ...[
            if (i > 0) _text('  ·  ', size: 7.5, color: _grey),
            _text(label[i].replaceAll('\n', ' '), size: 7.5, color: _grey),
          ],
          pw.Spacer(),
          _text('Page ${context.pageNumber} of ${context.pagesCount}',
              size: 7.5, color: _grey),
        ],
      ),
    );

pw.Widget _heading(String title, String subtitle, String printed) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(child: _text(title, size: 18, bold: true)),
            _text('Printed $printed', size: 8, color: _grey),
          ],
        ),
        pw.SizedBox(height: 2),
        _text(subtitle, size: 11),
        pw.SizedBox(height: 8),
        pw.Divider(color: _rule, thickness: 0.8),
        pw.SizedBox(height: 6),
      ],
    );

pw.Widget _stat(String label, String value) => pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.only(right: 6),
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _rule, width: 0.8),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _text(label, size: 7.5, color: _grey),
            pw.SizedBox(height: 2),
            _text(value, size: 13, bold: true),
          ],
        ),
      ),
    );

pw.Widget _cell(String text, {bool bold = false, pw.TextAlign? align, double size = 8.5}) =>
    pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      // Left by default, so an Arabic name lines up with the names around it.
      child: _text(text, size: size, bold: bold, align: align ?? pw.TextAlign.left),
    );

pw.TableRow _headerRow(List<String> labels, {Set<int> centred = const {}}) => pw.TableRow(
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: PdfColors.black, width: 0.8)),
      ),
      repeat: true,
      children: [
        for (var i = 0; i < labels.length; i++)
          _cell(labels[i],
              bold: true, align: centred.contains(i) ? pw.TextAlign.center : null),
      ],
    );

// ---------------------------------------------------------------------------
// Grade sheet
// ---------------------------------------------------------------------------

/// The whole class's results for one exam, plus which questions they found
/// hard. `analytics` (from `/analytics/exams/<id>`) is optional.
Future<Uint8List> buildGradeSheet({
  required Map<String, dynamic> exam,
  required List<Map<String, dynamic>> results,
  Map<String, dynamic>? analytics,
  PdfPageFormat format = PdfPageFormat.a4,
  DateTime? printedAt,
}) async {
  final theme = await ReportFonts.theme();
  final examName = exam['examName']?.toString() ?? 'Exam';
  final printed = _stamp.format(printedAt ?? DateTime.now());

  // Alphabetical, the way a grade sheet is read, rather than by hand-in time.
  final rows = [...results]..sort((a, b) => (a['studentName']?.toString() ?? '')
      .toLowerCase()
      .compareTo((b['studentName']?.toString() ?? '').toLowerCase()));

  final percentages = rows.map(_percentage).toList();
  final count = percentages.length;
  final average = count == 0 ? 0 : percentages.reduce((a, b) => a + b) / count;
  final passed = percentages.where((p) => p >= passMark).length;

  final facts = <String>[
    if (exam['questionCount'] != null) '${exam['questionCount']} questions',
    if (exam['totalGrade'] != null) '${_marks(exam['totalGrade'])} marks',
    if (exam['timeLimit'] != null) '${exam['timeLimit']} min',
    'Pass mark ${passMark.round()}%',
  ].join('  ·  ');

  final questions = ((analytics?['questions'] as List?) ?? const [])
      .whereType<Map>()
      .map((q) => Map<String, dynamic>.from(q))
      .toList();

  final doc = pw.Document(title: '$examName grade sheet', author: 'BoardMaster');
  doc.addPage(
    pw.MultiPage(
      theme: theme,
      pageFormat: format,
      margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 28),
      footer: (context) => _footer(context, [examName, 'Grade sheet']),
      build: (context) => [
        _heading('Grade sheet', examName, printed),
        _text(facts, size: 8.5, color: _grey),
        pw.SizedBox(height: 10),
        pw.Row(children: [
          _stat('Submissions', '$count'),
          _stat('Average', count == 0 ? '-' : _percent(average)),
          _stat('Highest', count == 0 ? '-' : _percent(percentages.reduce((a, b) => a > b ? a : b))),
          _stat('Lowest', count == 0 ? '-' : _percent(percentages.reduce((a, b) => a < b ? a : b))),
          _stat('Passed', count == 0 ? '-' : '$passed of $count'),
        ]),
        pw.SizedBox(height: 14),
        if (rows.isEmpty)
          _text('Nobody has submitted this exam yet.', size: 10, color: _grey)
        else
          pw.Table(
            // Centred, so Arabic names (a taller font) sit level with the row.
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            columnWidths: const {
              0: pw.FixedColumnWidth(20),
              1: pw.FlexColumnWidth(3),
              2: pw.FlexColumnWidth(1.6),
              3: pw.FixedColumnWidth(46),
              4: pw.FixedColumnWidth(34),
              5: pw.FixedColumnWidth(32),
              6: pw.FixedColumnWidth(82),
              7: pw.FlexColumnWidth(1.3),
            },
            children: [
              _headerRow(
                ['#', 'Student', 'ID', 'Score', '%', 'Result', 'Submitted', 'Bench'],
                centred: {3, 4, 5},
              ),
              for (var i = 0; i < rows.length; i++)
                pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: i.isOdd ? _shade : null,
                    border: const pw.Border(bottom: pw.BorderSide(color: _rule, width: 0.4)),
                  ),
                  children: [
                    _cell('${i + 1}'),
                    _cell(rows[i]['studentName']?.toString() ?? 'Unknown'),
                    _cell(rows[i]['studentUsername']?.toString() ?? '-'),
                    _cell(
                      '${_marks(rows[i]['score'])}/${_marks(rows[i]['totalPossibleScore'])}',
                      align: pw.TextAlign.center,
                    ),
                    _cell(_percent(_percentage(rows[i])), align: pw.TextAlign.center),
                    _cell(
                      _percentage(rows[i]) >= passMark ? 'Pass' : 'Fail',
                      bold: _percentage(rows[i]) < passMark,
                      align: pw.TextAlign.center,
                    ),
                    _cell(_when(rows[i]['submittedAt'] ?? rows[i]['date_taken'])),
                    _cell(rows[i]['boardUid']?.toString() ?? '-'),
                  ],
                ),
            ],
          ),
        if (questions.isNotEmpty) ...[
          pw.SizedBox(height: 18),
          _text('Question analysis', size: 12, bold: true),
          pw.SizedBox(height: 2),
          _text('Share of students who got each question right. Low rates point '
              'at topics to revisit.',
              size: 8, color: _grey),
          pw.SizedBox(height: 6),
          pw.Table(
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            columnWidths: const {
              0: pw.FixedColumnWidth(22),
              1: pw.FlexColumnWidth(4),
              2: pw.FixedColumnWidth(48),
              3: pw.FixedColumnWidth(36),
              4: pw.FixedColumnWidth(58),
              5: pw.FixedColumnWidth(48),
            },
            children: [
              _headerRow(['Q', 'Question', 'Type', 'Marks', 'Right', 'Tries'],
                  centred: {3, 4, 5}),
              for (var i = 0; i < questions.length; i++)
                pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: i.isOdd ? _shade : null,
                    border: const pw.Border(bottom: pw.BorderSide(color: _rule, width: 0.4)),
                  ),
                  children: [
                    _cell('${questions[i]['questionNumber'] ?? i + 1}'),
                    _cell(questions[i]['questionText']?.toString() ?? ''),
                    _cell(questions[i]['questionType'] == 'MCQ' ? 'Choice' : 'Circuit'),
                    _cell(_marks(questions[i]['grade']), align: pw.TextAlign.center),
                    _cell(
                      '${questions[i]['correct'] ?? 0}/${questions[i]['answered'] ?? 0}'
                      ' (${_percent((questions[i]['correctRate'] as num?) ?? 0)})',
                      align: pw.TextAlign.center,
                    ),
                    _cell(
                      questions[i]['questionType'] == 'MCQ'
                          ? '-'
                          : _marks(questions[i]['averageBoardAttempts'] ?? 0),
                      align: pw.TextAlign.center,
                    ),
                  ],
                ),
            ],
          ),
        ],
        pw.SizedBox(height: 28),
        pw.Row(children: [
          _text('Instructor signature', size: 8.5, color: _grey),
          pw.SizedBox(width: 8),
          pw.Expanded(child: pw.Container(height: 0.6, color: PdfColors.black)),
          pw.SizedBox(width: 24),
          _text('Date', size: 8.5, color: _grey),
          pw.SizedBox(width: 8),
          pw.SizedBox(width: 110, child: pw.Container(height: 0.6, color: PdfColors.black)),
        ]),
      ],
    ),
  );
  return doc.save();
}

// ---------------------------------------------------------------------------
// Student reports
// ---------------------------------------------------------------------------

/// One exam report per student, each starting on a new page. The circuit
/// questions include the rows the board tested and what it measured, the
/// same evidence the app shows when a mark is disputed.
Future<Uint8List> buildStudentReports({
  required String examName,
  required List<StudentReport> reports,
  PdfPageFormat format = PdfPageFormat.a4,
  DateTime? printedAt,
}) async {
  final theme = await ReportFonts.theme();
  final printed = _stamp.format(printedAt ?? DateTime.now());
  final doc = pw.Document(
    title: reports.length == 1
        ? '$examName - ${reports.first.studentName}'
        : '$examName reports',
    author: 'BoardMaster',
  );

  for (final report in reports) {
    final attempt = report.attempt;
    final details = ((attempt['details'] as List?) ?? const [])
        .whereType<Map>()
        .map((d) => Map<String, dynamic>.from(d))
        .toList();
    final percentage = _percentage(attempt);
    final passed = percentage >= passMark;

    doc.addPage(
      pw.MultiPage(
        theme: theme,
        pageFormat: format,
        margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 28),
        footer: (context) => _footer(context, [examName, report.studentName]),
        build: (context) => [
          _heading('Exam report', examName, printed),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _text(report.studentName, size: 15, bold: true),
                    pw.SizedBox(height: 3),
                    _text(
                      [
                        if (report.studentId != null) 'ID ${report.studentId}',
                        'Submitted ${_when(attempt['submittedAt'] ?? attempt['date_taken'])}',
                        if (attempt['boardUid'] != null) 'Bench ${attempt['boardUid']}',
                      ].join('  ·  '),
                      size: 8.5,
                      color: _grey,
                    ),
                  ],
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.black, width: passed ? 0.8 : 1.6),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    _text(
                      '${_marks(attempt['score'])} / ${_marks(attempt['totalPossibleScore'])}',
                      size: 16,
                      bold: true,
                    ),
                    _text('${_percent(percentage)}  ·  ${passed ? 'Pass' : 'Fail'}',
                        size: 9, bold: !passed),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          if (details.isEmpty)
            _text('No answers were recorded for this attempt.', size: 10, color: _grey),
          for (final detail in details) ..._question(detail),
        ],
      ),
    );
  }
  return doc.save();
}

List<pw.Widget> _question(Map<String, dynamic> detail) {
  final isMcq = detail['questionType'] == 'MCQ';
  final correct = detail['isCorrect'] == true;
  final answered = detail['studentAnswer'] != null && detail['studentAnswer'] != 'Unanswered';
  final verdict = !answered ? 'Not answered' : (correct ? 'Correct' : 'Incorrect');

  final truthTable =
      detail['truthTable'] is Map ? Map<String, dynamic>.from(detail['truthTable'] as Map) : null;
  final report = detail['failureDetails'] is Map
      ? Map<String, dynamic>.from(detail['failureDetails'] as Map)
      : null;

  return [
    pw.Container(
      margin: const pw.EdgeInsets.only(top: 8, bottom: 4),
      padding: const pw.EdgeInsets.only(bottom: 3),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _rule, width: 0.6)),
      ),
      child: pw.Row(
        children: [
          _text('Question ${detail['questionNumber'] ?? ''}', size: 10.5, bold: true),
          pw.SizedBox(width: 8),
          _text(isMcq ? 'Multiple choice' : 'Circuit on the board', size: 8.5, color: _grey),
          pw.Spacer(),
          _text('${_marks(detail['awarded'])} / ${_marks(detail['gradeWeight'])} marks  ·  $verdict',
              size: 9, bold: !correct),
        ],
      ),
    ),
    _text(detail['questionText']?.toString() ?? '', size: 9.5),
    pw.SizedBox(height: 4),
    if (isMcq) ...[
      _text('Answer given: ${detail['studentAnswer'] ?? 'Unanswered'}', size: 9),
      if (!correct) _text('Correct answer: ${detail['expectedAnswer'] ?? '-'}', size: 9),
    ] else ...[
      _text(
        'Board tries: ${detail['attemptsUsed'] ?? 0}  ·  '
        'Checked by the board: ${detail['verifiedByBoard'] == true ? 'yes' : 'no'}',
        size: 9,
      ),
      if (truthTable != null) ...[
        pw.SizedBox(height: 5),
        _truthTable(truthTable, report),
      ],
    ],
    pw.SizedBox(height: 6),
  ];
}

/// The truth table as the board checked it. Where the board read something
/// other than expected, the cell shows both, e.g. "1 (read 0)", as on screen.
pw.Widget _truthTable(Map<String, dynamic> truthTable, Map<String, dynamic>? report) {
  final inputs = (truthTable['inputs'] as List?)?.map((e) => e.toString()).toList() ?? [];
  final outputs = (truthTable['outputs'] as List?)?.map((e) => e.toString()).toList() ?? [];
  final rows = ((truthTable['table'] as List?) ?? const [])
      .whereType<Map>()
      .map((r) => Map<String, dynamic>.from(r))
      .toList();
  if (rows.isEmpty) return _text('This circuit has no truth table.', size: 9, color: _grey);

  final clock = truthTable['clock']?.toString();
  final dataInputs = inputs.where((i) => i != clock).toList();

  final results = <int, Map<String, dynamic>>{};
  final reported = report?['rows'];
  if (reported is List) {
    for (var i = 0; i < reported.length; i++) {
      final row = reported[i];
      if (row is Map) {
        results[row['index'] is int ? row['index'] as int : i] = Map<String, dynamic>.from(row);
      }
    }
  }
  final checked = results.isNotEmpty;

  String outputCell(Map<String, dynamic> row, String name, Map<String, dynamic>? result) {
    final expected = row[name];
    final measured = result?['measured'] is Map ? (result!['measured'] as Map)[name] : null;
    final disagrees = measured != null && expected is int && measured != expected;
    return disagrees ? '$expected (read $measured)' : '${expected ?? '-'}';
  }

  final headers = [
    ...dataInputs,
    if (clock != null) 'CLK',
    ...outputs,
    if (checked) 'Board',
  ];

  return pw.Table(
    border: pw.TableBorder.all(color: _rule, width: 0.5),
    defaultColumnWidth: const pw.IntrinsicColumnWidth(),
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _shade),
        repeat: true,
        children: [
          for (final h in headers) _cell(h, bold: true, align: pw.TextAlign.center, size: 8),
        ],
      ),
      for (var i = 0; i < rows.length; i++)
        pw.TableRow(
          children: [
            for (final name in dataInputs)
              _cell('${rows[i][name] ?? '-'}', align: pw.TextAlign.center, size: 8),
            if (clock != null)
              _cell(rows[i]['clockPulse'] == true ? 'pulse' : '-',
                  align: pw.TextAlign.center, size: 8),
            for (final name in outputs)
              _cell(outputCell(rows[i], name, results[i]),
                  align: pw.TextAlign.center,
                  size: 8,
                  bold: results[i]?['passed'] == false),
            if (checked)
              _cell(
                results[i] == null ? '-' : (results[i]!['passed'] == true ? 'OK' : 'Wrong'),
                align: pw.TextAlign.center,
                size: 8,
                bold: results[i]?['passed'] == false,
              ),
          ],
        ),
    ],
  );
}
