import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:boardmaster/services/lab_host.dart';

void main() {
  late Directory root;

  setUp(() {
    // project/
    //   host/Start Lab.bat, host/start_host.py
    //   boardmaster/build/windows/x64/runner/Debug/   (where the .exe lives)
    root = Directory.systemTemp.createTempSync('lab_host_test');
    final sep = Platform.pathSeparator;
    Directory('${root.path}${sep}host').createSync();
    File('${root.path}${sep}host$sep${LabHost.launcher}').writeAsStringSync('@echo off');
    File('${root.path}${sep}host${sep}start_host.py').writeAsStringSync('');
    Directory('${root.path}${sep}boardmaster${sep}build${sep}windows${sep}x64${sep}runner${sep}Debug')
        .createSync(recursive: true);
  });

  tearDown(() => root.deleteSync(recursive: true));

  String hostPath() => '${root.path}${Platform.pathSeparator}host';

  group('finding the host folder', () {
    test('walks up from a development build of the app', () {
      final exeDir = Directory(
        [root.path, 'boardmaster', 'build', 'windows', 'x64', 'runner', 'Debug']
            .join(Platform.pathSeparator),
      );
      expect(LabHost.findHostDir([exeDir])?.path, hostPath());
    });

    test('accepts the project folder or the host folder itself', () {
      expect(LabHost.findHostDir([root], maxLevels: 0)?.path, hostPath());
      expect(LabHost.findHostDir([Directory(hostPath())], maxLevels: 0)?.path, hostPath());
    });

    test('needs both the launcher and the script', () {
      File('${hostPath()}${Platform.pathSeparator}start_host.py').deleteSync();
      expect(LabHost.findHostDir([root]), isNull);
    });

    test('gives up at the drive root instead of looping', () {
      final elsewhere = Directory.systemTemp.createTempSync('no_lab_here');
      addTearDown(() => elsewhere.deleteSync(recursive: true));
      expect(LabHost.findHostDir([elsewhere], maxLevels: 64), isNull);
    });
  });

  group('pid file', () {
    test('reads the host and its console window', () {
      final info = LabHost.parsePidFile('{"pid": 4242, "api_port": 5055, "console_pid": 17}');
      expect(info?.pid, 4242);
      expect(info?.consolePid, 17);
      expect(info?.apiPort, 5055);
    });

    test('a host started from a terminal has no console to close', () {
      final info = LabHost.parsePidFile('{"pid": 4242, "api_port": 5000, "mqtt_port": 1883}');
      expect(info?.consolePid, isNull);
    });

    test('ignores anything else', () {
      expect(LabHost.parsePidFile(''), isNull);
      expect(LabHost.parsePidFile('not json'), isNull);
      expect(LabHost.parsePidFile('{"pid": "4242"}'), isNull);
      expect(LabHost.parsePidFile('[1, 2]'), isNull);
    });
  });
}
