import 'dart:async';

import '../models/pc_device.dart';
import '../models/pc_telemetry.dart';

/// Result returned when pairing a phone with a Windows PC via 6-digit PIN.
class PairingSuccess {
  const PairingSuccess({
    required this.deviceId,
    required this.deviceToken,
    required this.hostname,
    required this.certFingerprint,
  });

  final String deviceId;
  final String deviceToken;
  final String hostname;
  final String certFingerprint;
}

/// Structured exception thrown by LAN discovery or WebSocket transport layers.
class TransportException implements Exception {
  const TransportException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => '$code: $message';
}

/// Asynchronous events emitted from the transport layer to ConnectionProvider.
sealed class PcTransportEvent {
  const PcTransportEvent();
}

class PcTelemetryEvent extends PcTransportEvent {
  const PcTelemetryEvent(this.telemetry);
  final PcTelemetry telemetry;
}

class PcLatencyEvent extends PcTransportEvent {
  const PcLatencyEvent(this.latencyMs);
  final double latencyMs;
}

class PcDisconnectedEvent extends PcTransportEvent {
  const PcDisconnectedEvent({required this.reason, this.wasError = false});
  final String reason;
  final bool wasError;
}

/// Transport contract implemented in Phase 4 for live LAN UDP + WSS communication.
abstract class PcTransportGateway {
  Stream<PcTransportEvent> get events;

  Future<List<DiscoveredPc>> scanLan({Duration timeout});

  Future<PairingSuccess> connectAndPair({
    required String ipAddress,
    required int port,
    required bool useTls,
    required String pin,
    required String deviceName,
    String? expectedFingerprint,
  });

  Future<String> connectAndAuthenticate({
    required String ipAddress,
    required int port,
    required bool useTls,
    required String deviceId,
    required String deviceToken,
    String? expectedFingerprint,
  });

  Future<void> sendCommand({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    String? requestId,
  });

  Future<Map<String, dynamic>?> sendRequest({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    Duration timeout = const Duration(seconds: 5),
  });

  Future<void> requestTelemetry();

  Future<void> emergencyDisconnect();

  Future<void> dispose();
}

/// Phase 3 UI gateway before Phase 4 LAN socket transport is wired in.
class PhaseThreePreviewGateway implements PcTransportGateway {
  final StreamController<PcTransportEvent> _controller =
      StreamController<PcTransportEvent>.broadcast();

  @override
  Stream<PcTransportEvent> get events => _controller.stream;

  @override
  Future<List<DiscoveredPc>> scanLan({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    return const [];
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
    throw const TransportException(
      'PHASE4_PENDING',
      'Live LAN WebSocket pairing activates in Phase 4. Your UI & validation are ready.',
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
    throw const TransportException(
      'PHASE4_PENDING',
      'Live LAN WebSocket connection activates in Phase 4.',
    );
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
