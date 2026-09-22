import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:boardmaster/services/lab_discovery.dart';

List<int> _json(Object value) => utf8.encode(jsonEncode(value));

void main() {
  group('LabDiscovery.parse', () {
    test('reads a lab host beacon', () {
      final beacon = LabDiscovery.parse(_json({
        'service': 'smartlogic-lab',
        'api': 'http://192.168.1.50:5000',
        'mqtt_host': '192.168.1.50',
        'mqtt_port': 1883,
      }));
      expect(beacon, isNotNull);
      expect(beacon!.serverUrl, 'http://192.168.1.50:5000');
      expect(beacon.mqttHost, '192.168.1.50');
      expect(beacon.mqttPort, 1883);
    });

    test('defaults the MQTT port when it is missing', () {
      final beacon = LabDiscovery.parse(_json({
        'service': 'smartlogic-lab',
        'api': 'http://10.0.0.2:5000',
        'mqtt_host': '10.0.0.2',
      }));
      expect(beacon?.mqttPort, 1883);
    });

    test('ignores other services, bad fields and garbage', () {
      expect(
        LabDiscovery.parse(_json({
          'service': 'someone-else',
          'api': 'http://x:1',
          'mqtt_host': 'x',
        })),
        isNull,
      );
      expect(
        LabDiscovery.parse(_json({'service': 'smartlogic-lab', 'api': ''})),
        isNull,
      );
      expect(LabDiscovery.parse(_json([1, 2, 3])), isNull);
      expect(LabDiscovery.parse(utf8.encode('not json at all')), isNull);
      expect(LabDiscovery.parse([0xff, 0xfe, 0x00]), isNull);
    });
  });

  test('never hands a board an address that means "this machine"', () {
    for (final host in ['127.0.0.1', '127.1.2.3', 'localhost', 'LOCALHOST', '::1', '0.0.0.0', '', '  ']) {
      expect(LabDiscovery.isUsableBoardBroker(host), isFalse, reason: host);
    }
    for (final host in ['192.168.1.50', '10.0.0.2', 'lab-pc.local', 'broker.emqx.io']) {
      expect(LabDiscovery.isUsableBoardBroker(host), isTrue, reason: host);
    }
  });

  test('tells networks apart the way a home or lab router numbers them', () {
    expect(LabDiscovery.looksLikeSameNetwork('192.168.0.110', '192.168.0.57'), isTrue);
    expect(LabDiscovery.looksLikeSameNetwork('192.168.1.18', '192.168.0.110'), isFalse);
    expect(LabDiscovery.looksLikeSameNetwork('10.0.0.5', '10.0.1.5'), isFalse);
    expect(LabDiscovery.looksLikeSameNetwork('lab-pc.local', '192.168.0.1'), isNull);
    expect(LabDiscovery.looksLikeSameNetwork('192.168.0', '192.168.0.1'), isNull);
    expect(LabDiscovery.looksLikeSameNetwork('192.168.0.300', '192.168.0.1'), isNull);
  });

  group('LabDiscovery.find', () {
    // A spare port, so the test never clashes with a real lab host running
    // on this machine.
    const testPort = 50599;

    test('hears a beacon sent over UDP', () async {
      final listening = LabDiscovery.find(
        timeout: const Duration(seconds: 5),
        listenPort: testPort,
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));

      final sender = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
      // Noise first: it must be skipped, not end the search.
      sender.send(utf8.encode('hello'), InternetAddress.loopbackIPv4, testPort);
      sender.send(
        _json({
          'service': 'smartlogic-lab',
          'api': 'http://127.0.0.1:5000',
          'mqtt_host': '127.0.0.1',
          'mqtt_port': 18830,
        }),
        InternetAddress.loopbackIPv4,
        testPort,
      );

      final beacon = await listening;
      sender.close();
      expect(beacon, isNotNull);
      expect(beacon!.mqttPort, 18830);
    });

    test('gives up quietly when nobody answers', () async {
      final started = DateTime.now();
      final beacon = await LabDiscovery.find(
        timeout: const Duration(milliseconds: 600),
        listenPort: testPort,
      );
      expect(beacon, isNull);
      expect(DateTime.now().difference(started).inSeconds, lessThan(3));
    });
  });
}
