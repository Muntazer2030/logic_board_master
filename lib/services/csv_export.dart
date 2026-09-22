import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Writes an exported CSV somewhere the instructor can actually retrieve it.
///
/// No share sheet: the `share_plus` Gradle plugin pulls an old Kotlin compiler
/// that fails to build against this project's toolchain. Writing to shared
/// storage and showing the path works on every platform and adds no native
/// dependency.
class CsvExport {
  /// Saves [bytes] as [fileName] and returns the full path.
  static Future<String> save(List<int> bytes, String fileName) async {
    final directory = await _targetDirectory();
    final file = File('${directory.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Prefers a directory the user can browse to, and falls back to the app's
  /// own documents directory when that is not available.
  static Future<Directory> _targetDirectory() async {
    if (Platform.isAndroid) {
      try {
        final directories = await getExternalStorageDirectories(
          type: StorageDirectory.documents,
        );
        if (directories != null && directories.isNotEmpty) {
          return directories.first;
        }
      } catch (_) {
        // Fall through to the app documents directory.
      }
    }
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      final downloads = await getDownloadsDirectory();
      if (downloads != null) return downloads;
    }
    return getApplicationDocumentsDirectory();
  }

  /// Turns an exam or file name into something safe for a file system.
  static String safeFileName(String raw, {String suffix = '.csv'}) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
        .replaceAll(RegExp(r'\s+'), '-');
    return '${cleaned.isEmpty ? 'export' : cleaned}$suffix';
  }

  static Future<void> copyPath(String path) =>
      Clipboard.setData(ClipboardData(text: path));
}
