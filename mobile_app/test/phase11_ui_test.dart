import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:pc_remote_controller/main.dart';
import 'package:pc_remote_controller/models/pc_device.dart';
import 'package:pc_remote_controller/services/pc_transport_gateway.dart';
import 'package:pc_remote_controller/services/storage_service.dart';
import 'package:pc_remote_controller/widgets/glow_card.dart';

class _MemStorage implements AppStorage {
  AppPreferencesData prefs = const AppPreferencesData();
  List<TrustedPcRecord> pcs = const [];

  @override
  Future<void> deleteCredentials(String deviceId) async {}

  @override
  Future<TrustedCredentials?> loadCredentials(String deviceId) async => null;

  @override
  Future<AppPreferencesData> loadPreferences() async => prefs;

  @override
  Future<List<TrustedPcRecord>> loadTrustedPcs() async => pcs;

  @override
  Future<void> saveCredentials(TrustedCredentials credentials) async {}

  @override
  Future<void> savePreferences(AppPreferencesData data) async => prefs = data;

  @override
  Future<void> saveTrustedPcs(List<TrustedPcRecord> pcs) async => this.pcs = pcs;
}

class _NoOpGateway implements PcTransportGateway {
  final StreamController<PcTransportEvent> _controller =
      StreamController<PcTransportEvent>.broadcast();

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
  }) async =>
      throw const TransportException('NONE', 'No-op');

  @override
  Future<String> connectAndAuthenticate({
    required String ipAddress,
    required int port,
    required bool useTls,
    required String deviceId,
    required String deviceToken,
    String? expectedFingerprint,
  }) async =>
      'PC';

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
  Future<void> dispose() async => _controller.close();
}

void main() {
  testWidgets('Phase 11 branded header, tactile quick cards, and dark theme render cleanly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      PcRemoteControllerApp(
        storage: _MemStorage(),
        gateway: _NoOpGateway(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppLogoBadge), findsOneWidget);
    expect(find.byType(TactilePressScale), findsAtLeastNWidgets(4));
  });
}
