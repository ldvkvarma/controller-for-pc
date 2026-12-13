import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/app_constants.dart';
import '../models/connection_status.dart';
import '../models/pc_device.dart';
import '../models/pc_telemetry.dart';
import '../services/pc_transport_gateway.dart';
import '../services/storage_service.dart';

/// Coordinates LAN PC discovery, PIN pairing, trusted-device auth, auto-reconnect, and telemetry.
class ConnectionProvider extends ChangeNotifier {
  ConnectionProvider({
    required AppStorage storage,
    required PcTransportGateway gateway,
    bool Function()? isAutoReconnectEnabled,
  })  : _storage = storage,
        _gateway = gateway,
        _isAutoReconnectEnabled = isAutoReconnectEnabled ?? (() => true) {
    _eventSub = _gateway.events.listen(_handleTransportEvent);
  }

  static const int _maxReconnectAttempts = 4;

  final AppStorage _storage;
  final PcTransportGateway _gateway;
  final bool Function() _isAutoReconnectEnabled;
  StreamSubscription<PcTransportEvent>? _eventSub;
  Timer? _reconnectTimer;

  PcConnectionPhase _phase = PcConnectionPhase.disconnected;
  List<DiscoveredPc> _discoveredPcs = const [];
  List<TrustedPcRecord> _trustedPcs = const [];
  TrustedPcRecord? _activeRecord;
  String _activeHostname = '';
  String _activeIp = '';
  int _activePort = AppConstants.defaultWsPort;
  bool _activeUseTls = true;
  double? _latencyMs;
  PcTelemetry? _telemetry;
  String? _statusMessage;
  String? _lastError;
  int _reconnectAttempts = 0;

  PcConnectionPhase get phase => _phase;
  bool get isConnected => _phase == PcConnectionPhase.connected;
  List<DiscoveredPc> get discoveredPcs => _discoveredPcs;
  List<TrustedPcRecord> get trustedPcs => _trustedPcs;
  String get activeHostname => _activeHostname;
  String get activeIp => _activeIp;
  int get activePort => _activePort;
  bool get activeUseTls => _activeUseTls;
  double? get latencyMs => _latencyMs;
  PcTelemetry? get telemetry => _telemetry;
  String? get statusMessage => _statusMessage;
  String? get lastError => _lastError;

  ConnectionQuality get quality => qualityFromLatency(_latencyMs, isConnected);

  Future<void> initialize() async {
    _trustedPcs = await _storage.loadTrustedPcs();
    notifyListeners();
  }

  Future<void> scanLocalNetwork() async {
    if (_phase.isBusy) return;
    _cancelReconnect();
    final previousPhase = _phase;
    _phase = PcConnectionPhase.discovering;
    _lastError = null;
    _statusMessage = 'Scanning local router network...';
    notifyListeners();

    try {
      final results = await _gateway.scanLan(timeout: AppConstants.discoveryTimeout);
      _discoveredPcs = results;
      _phase = previousPhase == PcConnectionPhase.connected
          ? PcConnectionPhase.connected
          : PcConnectionPhase.disconnected;
      _statusMessage = results.isEmpty
          ? 'No PCs found automatically. Check main.py & Private Firewall, or use Manual IP.'
          : 'Found ${results.length} Windows PC(s) on your LAN.';
    } catch (err) {
      _phase = PcConnectionPhase.error;
      _lastError = err.toString();
      _statusMessage = 'LAN discovery failed.';
    }
    notifyListeners();
  }

  Future<bool> pairWithPin({
    required String ipAddress,
    required int port,
    required bool useTls,
    required String pin,
    required String deviceName,
    String? expectedFingerprint,
  }) async {
    _cancelReconnect();
    _phase = PcConnectionPhase.authenticating;
    _lastError = null;
    _statusMessage = 'Verifying pairing PIN with $ipAddress...';
    notifyListeners();

    try {
      final result = await _gateway.connectAndPair(
        ipAddress: ipAddress.trim(),
        port: port,
        useTls: useTls,
        pin: pin.trim(),
        deviceName: deviceName,
        expectedFingerprint: expectedFingerprint,
      );

      await _storage.saveCredentials(
        TrustedCredentials(
          deviceId: result.deviceId,
          deviceToken: result.deviceToken,
          certFingerprint: result.certFingerprint,
        ),
      );

      final updatedRecord = TrustedPcRecord(
        deviceId: result.deviceId,
        hostname: result.hostname,
        ipAddress: ipAddress.trim(),
        wsPort: port,
        useTls: useTls,
        pairedAtIso: DateTime.now().toIso8601String(),
      );

      final updatedList = [
        updatedRecord,
        ..._trustedPcs.where((pc) => pc.deviceId != result.deviceId),
      ];
      _trustedPcs = updatedList;
      await _storage.saveTrustedPcs(updatedList);

      _activeRecord = updatedRecord;
      _activeHostname = result.hostname;
      _activeIp = ipAddress.trim();
      _activePort = port;
      _activeUseTls = useTls;
      _reconnectAttempts = 0;
      _phase = PcConnectionPhase.connected;
      _statusMessage = 'Paired & connected to ${result.hostname}.';
      notifyListeners();
      unawaited(_gateway.requestTelemetry());
      return true;
    } on TransportException catch (err) {
      _phase = PcConnectionPhase.error;
      _lastError = err.message;
      _statusMessage = err.message;
      notifyListeners();
      return false;
    } catch (err) {
      _phase = PcConnectionPhase.error;
      _lastError = err.toString();
      _statusMessage = 'Pairing failed.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> connectToTrustedPc(TrustedPcRecord pc) async {
    _cancelReconnect();
    return _authenticateTrustedPc(pc, isReconnect: false);
  }

  Future<bool> _authenticateTrustedPc(
    TrustedPcRecord pc, {
    required bool isReconnect,
  }) async {
    final creds = await _storage.loadCredentials(pc.deviceId);
    if (creds == null) {
      _phase = PcConnectionPhase.pairingRequired;
      _lastError = 'Saved token missing for ${pc.hostname}. Pair again using PIN.';
      _statusMessage = _lastError;
      notifyListeners();
      return false;
    }

    _phase = isReconnect
        ? PcConnectionPhase.reconnecting
        : PcConnectionPhase.connecting;
    _lastError = null;
    _statusMessage = isReconnect
        ? 'Reconnecting to ${pc.hostname} (attempt $_reconnectAttempts/$_maxReconnectAttempts)...'
        : 'Connecting to ${pc.hostname} (${pc.ipAddress})...';
    notifyListeners();

    try {
      final resolvedHostname = await _gateway.connectAndAuthenticate(
        ipAddress: pc.ipAddress,
        port: pc.wsPort,
        useTls: pc.useTls,
        deviceId: creds.deviceId,
        deviceToken: creds.deviceToken,
        expectedFingerprint:
            creds.certFingerprint.isEmpty ? null : creds.certFingerprint,
      );

      _activeRecord = pc;
      _activeHostname =
          resolvedHostname.isNotEmpty ? resolvedHostname : pc.hostname;
      _activeIp = pc.ipAddress;
      _activePort = pc.wsPort;
      _activeUseTls = pc.useTls;
      _reconnectAttempts = 0;
      _phase = PcConnectionPhase.connected;
      _statusMessage = 'Connected to $_activeHostname.';
      notifyListeners();
      unawaited(_gateway.requestTelemetry());
      return true;
    } on TransportException catch (err) {
      if (isReconnect && _reconnectAttempts < _maxReconnectAttempts) {
        _scheduleReconnect(pc);
        return false;
      }
      _phase = PcConnectionPhase.error;
      _lastError = err.message;
      _statusMessage = err.message;
      notifyListeners();
      return false;
    } catch (err) {
      if (isReconnect && _reconnectAttempts < _maxReconnectAttempts) {
        _scheduleReconnect(pc);
        return false;
      }
      _phase = PcConnectionPhase.error;
      _lastError = err.toString();
      _statusMessage = 'Connection failed.';
      notifyListeners();
      return false;
    }
  }

  Future<void> sendCommand({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    String? requestId,
  }) {
    return _gateway.sendCommand(
      type: type,
      action: action,
      payload: payload,
      requestId: requestId,
    );
  }

  Future<Map<String, dynamic>?> sendRequest({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    Duration timeout = const Duration(seconds: 5),
  }) {
    return _gateway.sendRequest(
      type: type,
      action: action,
      payload: payload,
      timeout: timeout,
    );
  }

  Future<void> forgetTrustedPc(String deviceId) async {
    if (_activeRecord?.deviceId == deviceId) {
      _activeRecord = null;
      _cancelReconnect();
    }
    await _storage.deleteCredentials(deviceId);
    _trustedPcs = _trustedPcs
        .where((pc) => pc.deviceId != deviceId)
        .toList(growable: false);
    await _storage.saveTrustedPcs(_trustedPcs);
    notifyListeners();
  }

  Future<void> forgetAllTrustedPcs() async {
    final ids = _trustedPcs.map((pc) => pc.deviceId).toList(growable: false);
    for (final id in ids) {
      await _storage.deleteCredentials(id);
    }
    _trustedPcs = const [];
    await _storage.saveTrustedPcs(const []);
    if (isConnected) {
      await emergencyDisconnect();
    } else {
      _activeRecord = null;
      _cancelReconnect();
      notifyListeners();
    }
  }

  Future<void> releaseHeldInputs() async {
    if (!isConnected) return;
    try {
      await _gateway.sendCommand(type: 'emergency_release');
    } catch (_) {}
  }

  Future<void> emergencyDisconnect() async {
    _cancelReconnect();
    _activeRecord = null;
    await _gateway.emergencyDisconnect();
    _phase = PcConnectionPhase.disconnected;
    _latencyMs = null;
    _telemetry = null;
    _statusMessage = 'Disconnected safely. Held inputs released.';
    notifyListeners();
  }

  void clearError() {
    _lastError = null;
    if (_phase == PcConnectionPhase.error) {
      _phase = PcConnectionPhase.disconnected;
    }
    notifyListeners();
  }

  void _scheduleReconnect(TrustedPcRecord pc) {
    _reconnectTimer?.cancel();
    _reconnectAttempts++;
    final delay = Duration(
      seconds: AppConstants.reconnectDelay.inSeconds * _reconnectAttempts,
    );
    _phase = PcConnectionPhase.reconnecting;
    _statusMessage =
        'Connection lost. Retrying ${pc.hostname} in ${delay.inSeconds}s...';
    notifyListeners();

    _reconnectTimer = Timer(delay, () {
      if (_activeRecord?.deviceId == pc.deviceId) {
        unawaited(_authenticateTrustedPc(pc, isReconnect: true));
      }
    });
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempts = 0;
  }

  void _handleTransportEvent(PcTransportEvent event) {
    switch (event) {
      case PcTelemetryEvent(:final telemetry):
        _telemetry = telemetry;
        if (telemetry.latencyMs != null) {
          _latencyMs = telemetry.latencyMs;
        }
        notifyListeners();
      case PcLatencyEvent(:final latencyMs):
        _latencyMs = latencyMs;
        notifyListeners();
      case PcDisconnectedEvent(:final reason, :final wasError):
        _latencyMs = null;
        _telemetry = null;
        final canAutoReconnect = wasError &&
            _isAutoReconnectEnabled() &&
            _activeRecord != null &&
            _reconnectAttempts < _maxReconnectAttempts;

        if (canAutoReconnect) {
          _scheduleReconnect(_activeRecord!);
          return;
        }

        _phase = wasError ? PcConnectionPhase.error : PcConnectionPhase.disconnected;
        _statusMessage = reason;
        if (wasError) _lastError = reason;
        notifyListeners();
    }
  }

  @override
  void dispose() {
    _cancelReconnect();
    _eventSub?.cancel();
    unawaited(_gateway.dispose());
    super.dispose();
  }
}
