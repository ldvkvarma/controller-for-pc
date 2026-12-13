import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:pc_remote_controller/main.dart';
import 'package:pc_remote_controller/models/pc_device.dart';
import 'package:pc_remote_controller/models/pc_telemetry.dart';
import 'package:pc_remote_controller/providers/connection_provider.dart';
import 'package:pc_remote_controller/providers/settings_provider.dart';
import 'package:pc_remote_controller/screens/gaming_screen.dart';
import 'package:pc_remote_controller/services/pc_transport_gateway.dart';
import 'package:pc_remote_controller/services/storage_service.dart';

class _MemStorage implements AppStorage {
  AppPreferencesData prefs = const AppPreferencesData(
    activeGamingProfileId: 'xbox_standard',
  );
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

class _XInputGateway implements PcTransportGateway {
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
  Future<void> requestTelemetry() async {
    _controller.add(
      const PcTelemetryEvent(
        PcTelemetry(
          hostname: 'Desktop-PC',
          os: 'Windows 11',
          lanIps: ['192.168.1.100'],
          cpuPercent: 18,
          memoryPercent: 52,
          xinputAvailable: true,
          uptimeSec: 100,
        ),
      ),
    );
  }

  @override
  Future<void> emergencyDisconnect() async {}

  @override
  Future<void> dispose() async => _controller.close();
}

void main() {
  testWidgets('GamingScreen activates Xbox 360 XInput mode when ViGEmBus is ready', (
    WidgetTester tester,
  ) async {
    final storage = _MemStorage();
    final gateway = _XInputGateway();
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

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: connection),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: GamingScreen(onGoHome: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ListView), findsNothing);
    expect(find.text('Xbox 360 XInput Active'), findsOneWidget);
    expect(find.text('Left Stick (Xbox)'), findsOneWidget);
    expect(find.text('L3'), findsOneWidget);
    expect(find.text('R3'), findsOneWidget);

    final configMsgs = gateway.sent.where((m) => m['action'] == 'config').toList();
    expect(configMsgs.isNotEmpty, isTrue);
    expect(configMsgs.last['payload']['mode'], 'xinput');
  });

  testWidgets('MainShellScreen hides bottom NavigationBar in Gaming and restores on exit', (
    WidgetTester tester,
  ) async {
    final storage = _MemStorage();
    final gateway = _XInputGateway();

    await tester.pumpWidget(
      PcRemoteControllerApp(storage: storage, gateway: gateway),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('Gaming'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.byTooltip('Exit Gaming'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
