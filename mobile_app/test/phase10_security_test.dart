import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:pc_remote_controller/models/pc_device.dart';
import 'package:pc_remote_controller/providers/connection_provider.dart';
import 'package:pc_remote_controller/providers/settings_provider.dart';
import 'package:pc_remote_controller/screens/settings_screen.dart';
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

class _SecurityGateway implements PcTransportGateway {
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
      deviceId: 'dev_sec_1',
      deviceToken: 'tok_sec_1',
      hostname: 'Desktop-PC',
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
      'Desktop-PC';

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
  testWidgets('SettingsScreen releases held inputs and clears all trusted PCs with confirmation', (
    WidgetTester tester,
  ) async {
    final storage = _MemStorage();
    final gateway = _SecurityGateway();
    final settings = SettingsProvider(storage: storage);
    await settings.load();
    final connection = ConnectionProvider(storage: storage, gateway: gateway);

    await connection.pairWithPin(
      ipAddress: '127.0.0.1',
      port: 8765,
      useTls: false,
      pin: '123456',
      deviceName: 'Android-Test',
    );
    expect(storage.pcs.length, 1);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: connection),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Release Inputs'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Release Inputs'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Release Inputs'));
    await tester.pumpAndSettle();
    expect(gateway.sent.last['type'], 'emergency_release');

    await tester.tap(find.text('Clear Trust'));
    await tester.pumpAndSettle();
    expect(find.text('Forget All Paired PCs?'), findsOneWidget);

    await tester.tap(find.text('Forget All'));
    await tester.pumpAndSettle();

    expect(connection.trustedPcs, isEmpty);
    expect(connection.isConnected, isFalse);
    expect(storage.creds, isEmpty);
  });
}
