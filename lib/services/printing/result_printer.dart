import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'result_documents.dart';

/// Opens the system print dialog for results. On Android and Windows the
/// dialog also offers "Save as PDF" / "Microsoft Print to PDF", so the same
/// button covers printing and keeping a copy.
class ResultPrinter {
  /// Where the system can print directly. When it cannot, the document is
  /// shared instead (e.g. to a PDF viewer or e-mail).
  static Future<bool> get _canPrint async {
    try {
      return (await Printing.info()).canPrint;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _output(
    String name,
    Future<Uint8List> Function(PdfPageFormat format) build,
  ) async {
    if (await _canPrint) {
      // Rebuilt for the paper size picked in the dialog (A4, Letter...).
      await Printing.layoutPdf(name: name, onLayout: build);
    } else {
      await Printing.sharePdf(bytes: await build(PdfPageFormat.a4), filename: '$name.pdf');
    }
  }

  static Future<void> gradeSheet({
    required Map<String, dynamic> exam,
    required List<Map<String, dynamic>> results,
    Map<String, dynamic>? analytics,
  }) {
    final examName = exam['examName']?.toString() ?? 'Exam';
    return _output(
      '$examName grade sheet',
      (format) => buildGradeSheet(
        exam: exam,
        results: results,
        analytics: analytics,
        format: format,
      ),
    );
  }

  static Future<void> studentReports({
    required String examName,
    required List<StudentReport> reports,
  }) {
    final name = reports.length == 1
        ? '$examName - ${reports.first.studentName}'
        : '$examName reports';
    return _output(
      name,
      (format) => buildStudentReports(examName: examName, reports: reports, format: format),
    );
  }
}
