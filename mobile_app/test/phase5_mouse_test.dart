import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:pc_remote_controller/controllers/mouse_input_controller.dart';
import 'package:pc_remote_controller/models/pc_device.dart';
import 'package:pc_remote_controller/providers/connection_provider.dart';
import 'package:pc_remote_controller/providers/settings_provider.dart';
import 'package:pc_remote_controller/screens/mouse_screen.dart';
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
  test('MouseInputController coalesces deltas and handles drag lock & clicks', () async {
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

    final mouse = MouseInputController(connection: connection, settings: settings);
    mouse.addMoveDelta(3, 4);
    mouse.addMoveDelta(2, 1);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(gateway.sent.where((m) => m['action'] == 'move').length, 1);

    await mouse.toggleDragLock();
    expect(mouse.isDragging, isTrue);
    expect(gateway.sent.last['action'], 'down');

    await mouse.toggleDragLock();
    expect(mouse.isDragging, isFalse);
    expect(gateway.sent.last['action'], 'up');

    await mouse.rightClick();
    expect(gateway.sent.last['action'], 'click');
    expect(gateway.sent.last['payload']['button'], 'right');

    mouse.dispose();
    connection.dispose();
  });

  testWidgets('MouseScreen renders touchpad, buttons and tuning sliders', (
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
            body: MouseScreen(onGoHome: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Left'), findsOneWidget);
    expect(find.text('Drag'), findsOneWidget);
    expect(find.text('2x Click'), findsOneWidget);
    expect(find.text('Right'), findsOneWidget);
    expect(find.text('SCROLL'), findsOneWidget);

    await tester.tap(find.text('Tune'));
    await tester.pumpAndSettle();
    expect(find.text('Cursor Speed'), findsOneWidget);
    expect(find.text('Scroll Speed'), findsOneWidget);

    await tester.tap(find.text('Drag'));
    await tester.pumpAndSettle();
    expect(find.text('Drop'), findsOneWidget);
    expect(gateway.sent.last['action'], 'down');
  });
}
