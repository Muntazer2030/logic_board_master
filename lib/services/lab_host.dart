import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Where the lab host stands, as seen from BoardMaster on the same PC.
enum LabHostState { stopped, starting, running, stopping }

/// Starts and stops the lab host (`host/Start Lab.bat`) on this PC.
///
/// Windows only: a phone cannot start programs on the lab PC. The host runs
/// in its own console window rather than inside BoardMaster, so the lab
/// keeps going if the app is closed mid-exam, and the first-run account
/// questions have somewhere to be answered.
class LabHost {
  static const _keyHostDir = 'lab_host_dir';
  static const launcher = 'Start Lab.bat';
  static const pidFileName = 'lab_host.pid';

  static bool get isSupported => !kIsWeb && Platform.isWindows;

  // ------------------------------------------------------------------
  // Finding the host folder
  // ------------------------------------------------------------------
  /// The `host` folder, from the saved setting or by walking up from the
  /// app and the working directory: a development build of BoardMaster
  /// lives inside the project, next to `host/`.
  static Future<Directory?> locate() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyHostDir);
    if (saved != null && isHostDir(Directory(saved))) return Directory(saved);

    final found = findHostDir([
      File(Platform.resolvedExecutable).parent,
      Directory.current,
    ]);
    if (found != null) await prefs.setString(_keyHostDir, found.path);
    return found;
  }

  /// Remembers a folder the instructor pointed at: either the project
  /// folder or its `host` folder. Returns null when neither holds the lab.
  static Future<Directory?> remember(String path) async {
    final found = findHostDir([Directory(path.trim())], maxLevels: 0);
    if (found == null) return null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyHostDir, found.path);
    return found;
  }

  @visibleForTesting
  static Directory? findHostDir(List<Directory> starts, {int maxLevels = 8}) {
    for (final start in starts) {
      var dir = start.absolute;
      for (var level = 0; level <= maxLevels; level++) {
        if (isHostDir(dir)) return dir;
        final child = Directory('${dir.path}${Platform.pathSeparator}host');
        if (isHostDir(child)) return child;
        final parent = dir.parent;
        if (parent.path == dir.path) break; // reached the drive root
        dir = parent;
      }
    }
    return null;
  }

  @visibleForTesting
  static bool isHostDir(Directory dir) =>
      File('${dir.path}${Platform.pathSeparator}$launcher').existsSync() &&
      File('${dir.path}${Platform.pathSeparator}start_host.py').existsSync();

  // ------------------------------------------------------------------
  // Status
  // ------------------------------------------------------------------
  /// True when a lab host answers on this PC. A 503 still counts: the host
  /// is up, its database just is not.
  static Future<bool> isRunning({int port = 5000}) async {
    try {
      final response = await http
          .get(Uri.parse('http://127.0.0.1:$port/health'))
          .timeout(const Duration(milliseconds: 1500));
      final body = jsonDecode(response.body);
      return body is Map && body.containsKey('database');
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------------
  // Start and stop
  // ------------------------------------------------------------------
  /// Opens the lab in its own console window, as double-clicking
  /// `Start Lab.bat` would.
  static Future<void> start(Directory hostDir, {Map<String, String>? environment}) async {
    // `start "" /D <dir> "Start Lab.bat"` gives the lab a console window of
    // its own that outlives BoardMaster. [environment] adds variables, e.g.
    // other ports (see host/README.md).
    await Process.start(
      'cmd.exe',
      ['/c', 'start', '', '/D', hostDir.path, launcher],
      environment: environment,
      mode: ProcessStartMode.detached,
    );
  }

  /// Stops the lab this PC is running. Returns false when there is nothing
  /// to stop or it could not be stopped.
  static Future<bool> stop(Directory hostDir) async {
    final pidFile = File('${hostDir.path}${Platform.pathSeparator}$pidFileName');
    if (!pidFile.existsSync()) return false;

    final info = parsePidFile(await pidFile.readAsString());
    if (info == null) return false;

    // Close the lab's own window when there is one (the host records it
    // only when started through Start Lab.bat); otherwise just the host.
    // /T takes the host down with its window.
    final consolePid = info.consolePid;
    final target = consolePid != null && await _imageName(consolePid) == 'cmd.exe'
        ? consolePid
        : info.pid;
    if (await _imageName(info.pid) != 'python.exe') {
      // Stale file: that process id now belongs to something else.
      await _tryDelete(pidFile);
      return false;
    }

    final result = await Process.run('taskkill', ['/PID', '$target', '/T', '/F']);
    await _tryDelete(pidFile);
    return result.exitCode == 0;
  }

  static LabHostPid? parsePidFile(String text) {
    try {
      final json = jsonDecode(text);
      if (json is! Map || json['pid'] is! int) return null;
      return LabHostPid(
        pid: json['pid'] as int,
        consolePid: json['console_pid'] is int ? json['console_pid'] as int : null,
        apiPort: json['api_port'] is int ? json['api_port'] as int : 5000,
      );
    } catch (_) {
      return null;
    }
  }

  /// The executable name of a running process, lower-case, or null.
  static Future<String?> _imageName(int pid) async {
    try {
      final result = await Process.run(
        'tasklist',
        ['/FI', 'PID eq $pid', '/FO', 'CSV', '/NH'],
      );
      final line = (result.stdout as String).trim();
      if (!line.startsWith('"')) return null; // "INFO: No tasks are running..."
      return line.substring(1, line.indexOf('"', 1)).toLowerCase();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _tryDelete(File file) async {
    try {
      await file.delete();
    } catch (_) {}
  }
}

class LabHostPid {
  const LabHostPid({required this.pid, this.consolePid, this.apiPort = 5000});

  final int pid;
  final int? consolePid;
  final int apiPort;
}
