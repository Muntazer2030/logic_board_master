import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:boardmaster/const/colors.dart';
import 'package:boardmaster/services/provisioning/ble_transport.dart';
import 'package:boardmaster/ui/screens/lab/board_setup_screen.dart';

Widget _app(Widget child) => MaterialApp(theme: buildDarkTheme(), home: child);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // A phone-sized screen, so any overflow fails the test.
  Future<void> phone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  test('bench id comes from the advertised name', () {
    final board = UnprovisionedBoard(
      BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF'),
      'LOGIC_BOARD_003',
      -65,
    );
    expect(board.benchId, 'BOARD_003');
    expect(board.bars, 3);
  });

  testWidgets('says so when the device has no Bluetooth', (tester) async {
    await phone(tester);
    await tester.pumpWidget(_app(const BoardSetupScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Bluetooth is not available'), findsOneWidget);
  });

  testWidgets('form checks the bench id, Wi-Fi name and password', (tester) async {
    await phone(tester);
    final board = UnprovisionedBoard(
      BluetoothDevice.fromId('AA:BB:CC:DD:EE:FF'),
      'LOGIC_BOARD_A1B2C3',
      -58,
    );
    await tester.pumpWidget(_app(BoardSetupScreen(debugBoard: board)));
    await tester.pumpAndSettle();

    // Prefilled from the advertised name.
    expect(find.widgetWithText(TextFormField, 'BOARD_A1B2C3'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'BOARD_A1B2C3'), 'BENCH 3/A');
    await tester.enterText(find.widgetWithText(TextFormField, 'Wi-Fi password'), 'short');
    await tester.ensureVisible(find.text('Set up board'));
    await tester.tap(find.text('Set up board'));
    await tester.pumpAndSettle();

    expect(find.text('Letters, digits, _ and - only'), findsOneWidget);
    expect(find.text('Enter the Wi-Fi name'), findsOneWidget);
    expect(find.text('Wi-Fi passwords are at least 8 characters'), findsOneWidget);
    // Still on the form: nothing was sent.
    expect(find.text('Set up board'), findsOneWidget);
  });
}
