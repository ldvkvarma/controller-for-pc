import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:pc_remote_controller/main.dart';
import 'package:pc_remote_controller/models/pc_device.dart';
import 'package:pc_remote_controller/services/pc_transport_gateway.dart';
import 'package:pc_remote_controller/services/storage_service.dart';

class _InMemoryStorage implements AppStorage {
  AppPreferencesData prefs = const AppPreferencesData();
  List<TrustedPcRecord> trustedPcs = const [];
  final Map<String, TrustedCredentials> creds = {};

  @override
  Future<void> deleteCredentials(String deviceId) async => creds.remove(deviceId);

  @override
  Future<TrustedCredentials?> loadCredentials(String deviceId) async => creds[deviceId];

  @override
  Future<AppPreferencesData> loadPreferences() async => prefs;

  @override
  Future<List<TrustedPcRecord>> loadTrustedPcs() async => trustedPcs;

  @override
  Future<void> saveCredentials(TrustedCredentials credentials) async {
    creds[credentials.deviceId] = credentials;
  }

  @override
  Future<void> savePreferences(AppPreferencesData data) async {
    prefs = data;
  }

  @override
  Future<void> saveTrustedPcs(List<TrustedPcRecord> pcs) async {
    trustedPcs = pcs;
  }
}

class _FakeTransportGateway implements PcTransportGateway {
  final StreamController<PcTransportEvent> _controller =
      StreamController<PcTransportEvent>.broadcast();

  @override
  Stream<PcTransportEvent> get events => _controller.stream;

  @override
  Future<List<DiscoveredPc>> scanLan({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    return const [
      DiscoveredPc(
        hostname: 'Desktop-PC',
        ipAddress: '192.168.1.100',
        wsPort: 8765,
        useTls: true,
        certFingerprint: 'ABC123',
        pairingActive: true,
      ),
    ];
  }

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
      deviceId: 'dev_test_01',
      deviceToken: 'tok_secret_01',
      hostname: 'Desktop-PC',
      certFingerprint: 'ABC123',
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
  }) async {
    return 'Desktop-PC';
  }

  @override
  Future<void> sendCommand({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    String? requestId,
  }) async {}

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
  Future<void> dispose() async {
    await _controller.close();
  }
}

void main() {
  testWidgets('Phase 3 Home, scan, pairing, navigation and Settings flow', (
    WidgetTester tester,
  ) async {
    final storage = _InMemoryStorage();
    final gateway = _FakeTransportGateway();

    await tester.pumpWidget(
      PcRemoteControllerApp(storage: storage, gateway: gateway),
    );
    await tester.pumpAndSettle();

    expect(find.text('Controller'), findsOneWidget);
    expect(find.text('No PC Connected'), findsOneWidget);
    expect(find.text('Quick-Access Controls'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Recently Used Profiles'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Recently Used Profiles'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Scan LAN'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );

    // Scan LAN populates discovered PC card
    await tester.tap(find.text('Scan LAN'));
    await tester.pumpAndSettle();
    expect(find.text('Discovered Windows PCs'), findsOneWidget);
    expect(find.text('Desktop-PC'), findsOneWidget);

    // Open Pair modal from discovered PC and enter 6-digit PIN
    await tester.tap(find.text('Pair'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, '6-Digit Pairing PIN'),
      '850664',
    );
    await tester.tap(find.text('Pair & Connect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Connected'), findsAtLeastNWidgets(1));
    expect(find.text('192.168.1.100:8765'), findsOneWidget);
    expect(storage.trustedPcs.length, 1);

    // Navigate to Settings tab and verify trusted PC is listed
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Trusted Windows PCs'), findsOneWidget);
    expect(find.text('Desktop-PC'), findsAtLeastNWidgets(1));
  });
}
