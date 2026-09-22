import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'esp_provisioning.dart';

/// A trainer board waiting to be set up. Unprovisioned boards advertise as
/// `LOGIC_<bench id>` (see ble_provisioning.c in the firmware).
class UnprovisionedBoard {
  const UnprovisionedBoard(this.device, this.name, this.rssi);

  final BluetoothDevice device;
  final String name;
  final int rssi;

  /// "LOGIC_BOARD_003" -> "BOARD_003".
  String get benchId => name.startsWith(BleProvisioning.namePrefix)
      ? name.substring(BleProvisioning.namePrefix.length)
      : name;

  /// Rough signal strength, 0 to 4 bars, for the list.
  int get bars => rssi >= -60
      ? 4
      : rssi >= -70
          ? 3
          : rssi >= -80
              ? 2
              : rssi >= -90
                  ? 1
                  : 0;
}

class BleProvisioning {
  static const String namePrefix = 'LOGIC_';

  /// The GATT "Characteristic User Description" descriptor. The board names
  /// each provisioning endpoint with one, which is how Espressif's own
  /// client finds them too, so the service UUID never has to be hardcoded.
  static final Guid _userDescription = Guid('2901');

  /// False on platforms without the Bluetooth plugin (desktop builds,
  /// tests) instead of throwing.
  static Future<bool> get isSupported async {
    try {
      return await FlutterBluePlus.isSupported;
    } catch (_) {
      return false;
    }
  }

  static Stream<BluetoothAdapterState> get adapterState => FlutterBluePlus.adapterState;

  /// Asks the system to switch Bluetooth on. Android only; iOS has no API
  /// for it, so there the user is pointed at Settings instead.
  static Future<bool> turnOn() async {
    try {
      await FlutterBluePlus.turnOn();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Scans for boards waiting to be set up, emitting the growing list.
  static Stream<List<UnprovisionedBoard>> scan({
    Duration timeout = const Duration(seconds: 12),
  }) {
    final controller = StreamController<List<UnprovisionedBoard>>();
    StreamSubscription<List<ScanResult>>? results;

    Future<void> start() async {
      results = FlutterBluePlus.scanResults.listen((found) {
        final boards = <UnprovisionedBoard>[
          for (final result in found)
            if (_nameOf(result).startsWith(namePrefix))
              UnprovisionedBoard(result.device, _nameOf(result), result.rssi),
        ]..sort((a, b) => b.rssi.compareTo(a.rssi));
        if (!controller.isClosed) controller.add(boards);
      }, onError: controller.addError);

      try {
        await FlutterBluePlus.startScan(withKeywords: [namePrefix], timeout: timeout);
        await FlutterBluePlus.isScanning.where((scanning) => !scanning).first;
      } catch (error) {
        if (!controller.isClosed) controller.addError(error);
      }
      await results?.cancel();
      await controller.close();
    }

    controller.onListen = start;
    controller.onCancel = () async {
      await results?.cancel();
      await FlutterBluePlus.stopScan();
    };
    return controller.stream;
  }

  static String _nameOf(ScanResult result) {
    final advertised = result.advertisementData.advName;
    return advertised.isNotEmpty ? advertised : result.device.platformName;
  }

  /// Connects and maps the board's provisioning endpoints.
  static Future<BleTransport> connect(UnprovisionedBoard board) async {
    final device = board.device;
    // flutter_blue_plus 2.x asks which license applies. This project is
    // coursework at an educational institution, which the FlutterBluePlus
    // License covers free of charge. Commercial use needs their paid
    // license (License.commercial); see the package's LICENSE.
    await device.connect(
      license: License.nonprofit,
      timeout: const Duration(seconds: 15),
    );

    try {
      final endpoints = <String, BluetoothCharacteristic>{};
      final services = await device.discoverServices();
      for (final service in services) {
        for (final characteristic in service.characteristics) {
          for (final descriptor in characteristic.descriptors) {
            if (descriptor.uuid != _userDescription) continue;
            final name = String.fromCharCodes(await descriptor.read())
                .replaceAll(String.fromCharCode(0), '')
                .trim()
                .toLowerCase();
            if (name.isNotEmpty) endpoints[name] = characteristic;
          }
        }
      }

      if (!endpoints.containsKey('prov-session') || !endpoints.containsKey('prov-config')) {
        throw const ProvisioningException(
          'This device does not offer Wi-Fi provisioning. It may already be '
          'set up; use "provision ble" on its serial console to reset it.',
        );
      }
      return BleTransport._(device, endpoints);
    } catch (_) {
      await device.disconnect();
      rethrow;
    }
  }
}

/// One request/response per endpoint: write the request to the endpoint's
/// characteristic, then read the reply back from it, as ESP-IDF's protocomm
/// BLE transport expects.
class BleTransport implements ProvisioningTransport {
  BleTransport._(this._device, this._endpoints);

  final BluetoothDevice _device;
  final Map<String, BluetoothCharacteristic> _endpoints;

  bool hasEndpoint(String name) => _endpoints.containsKey(name);

  @override
  Future<Uint8List> exchange(String endpoint, Uint8List request) async {
    final characteristic = _endpoints[endpoint];
    if (characteristic == null) {
      throw ProvisioningException('The board has no "$endpoint" endpoint.');
    }
    await characteristic.write(request, withoutResponse: false, allowLongWrite: true);
    return Uint8List.fromList(await characteristic.read());
  }

  Future<void> close() => _device.disconnect();
}
