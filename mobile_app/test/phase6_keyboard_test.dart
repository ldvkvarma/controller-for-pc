import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:pc_remote_controller/controllers/keyboard_input_controller.dart';
import 'package:pc_remote_controller/models/pc_device.dart';
import 'package:pc_remote_controller/providers/connection_provider.dart';
import 'package:pc_remote_controller/providers/settings_provider.dart';
import 'package:pc_remote_controller/screens/keyboard_screen.dart';
import 'package:pc_remote_controller/services/pc_transport_gateway.dart';
import 'package:pc_remote_controller/services/storage_service.dart';

class _MemStorage implements AppStorage {
  AppPreferencesData prefs = const AppPreferencesData();
  List<TrustedPcRecord> pcs = const [];
  final Map<String, TrustedCredentials> creds = {};

  @override
  Future<void> deleteCredentials(String deviceId) async => creds.remove(deviceId);

  @override
  Future<TrustedCredentials?> loadCredentials(String deviceId) async => creds[deviceId];

  @override
  Future<AppPreferencesData> loadPreferences() async => prefs;

  @override
  Future<List<TrustedPcRecord>> loadTrustedPcs() async => pcs;

  @override
  Future<void> saveCredentials(TrustedCredentials credentials) async {
    creds[credentials.deviceId] = credentials;
  }

  @override
  Future<void> savePreferences(AppPreferencesData data) async => prefs = data;

  @override
  Future<void> saveTrustedPcs(List<TrustedPcRecord> pcs) async => this.pcs = pcs;
}

class _RecordingGateway implements PcTransportGateway {
  final StreamController<PcTransportEvent> _controller =
      StreamController<PcTransportEvent>.broadcast();
  final List<Map<String, dynamic>> sent = [];

  @override
  Stream<PcTransportEvent> get events => _controller.stream;

  @override
  Future<List<DiscoveredPc>> scanLan({Duration timeout = const Duration(seconds: 3)}) async =>
      const [];

  @override
  Future<PairingSuccess> connectAndPair({
    required String ipAddress,
    required int port,
    required bool useTls,
    required String pin,
    required String deviceName,
    String? expectedFingerprint,
  }) async {
    return const PairingSuccess(
      deviceId: 'dev_1',
      deviceToken: 'tok_1',
      hostname: 'WindowsPC',
      certFingerprint: 'FP1',
    );
  }

  @override
  Future<String> connectAndAuthenticate({
    required String ipAddress,
    required int port,
    required bool useTls,
    required String deviceId,
    required String deviceToken,
    String? expectedFingerprint,
  }) async =>
      'WindowsPC';

  @override
  Future<void> sendCommand({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    String? requestId,
  }) async {
    sent.add({'type': type, 'action': action, 'payload': payload});
  }

  @override
  Future<Map<String, dynamic>?> sendRequest({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    Duration timeout = const Duration(seconds: 5),
  }) async =>
      null;

  @override
  Future<void> requestTelemetry() async {}

  @override
  Future<void> emergencyDisconnect() async {}

  @override
  Future<void> dispose() async => _controller.close();
}

void main() {
  test('KeyboardInputController handles sticky modifiers, hotkeys, and text', () async {
    final storage = _MemStorage();
    final gateway = _RecordingGateway();
    final settings = SettingsProvider(storage: storage);
    await settings.load();
    final connection = ConnectionProvider(storage: storage, gateway: gateway);

    await connection.pairWithPin(
      ipAddress: '127.0.0.1',
      port: 8765,
      useTls: false,
      pin: '123456',
      deviceName: 'Android Phone',
    );

    final kb = KeyboardInputController(connection: connection, settings: settings);
    kb.toggleModifier('ctrl');
    expect(kb.isModifierActive('ctrl'), isTrue);

    await kb.tapKey('c');
    expect(kb.isModifierActive('ctrl'), isFalse);
    expect(gateway.sent.last['action'], 'tap');
    expect(gateway.sent.last['payload']['key'], 'c');
    expect(gateway.sent.last['payload']['modifiers'], ['ctrl']);

    await kb.sendHotkey(['win', 'd']);
    expect(gateway.sent.last['action'], 'hotkey');

    await kb.sendText('Hello Windows');
    expect(gateway.sent.last['action'], 'text');
    expect(gateway.sent.last['payload']['text'], 'Hello Windows');

    kb.dispose();
    connection.dispose();
  });

  testWidgets('KeyboardScreen sends text, taps keys, and switches to Shortcuts', (
    WidgetTester tester,
  ) async {
    final storage = _MemStorage();
    final gateway = _RecordingGateway();
    final settings = SettingsProvider(storage: storage);
    await settings.load();
    final connection = ConnectionProvider(storage: storage, gateway: gateway);

    await connection.pairWithPin(
      ipAddress: '127.0.0.1',
      port: 8765,
      useTls: false,
      pin: '123456',
      deviceName: 'Android Phone',
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: connection),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: KeyboardScreen(onGoHome: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Test 123');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(gateway.sent.last['action'], 'text');
    expect(gateway.sent.last['payload']['text'], 'Test 123');

    await tester.tap(find.text('Shortcuts'));
    await tester.pumpAndSettle();
    expect(find.text('Show Desktop'), findsOneWidget);
    await tester.tap(find.text('Show Desktop'));
    await tester.pumpAndSettle();
    expect(gateway.sent.last['action'], 'hotkey');
    expect(gateway.sent.last['payload']['keys'], ['win', 'd']);
  });
}
