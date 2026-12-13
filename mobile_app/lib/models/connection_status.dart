/// Lifecycle phases of the phone-to-PC connection.
enum PcConnectionPhase {
  disconnected,
  discovering,
  connecting,
  pairingRequired,
  authenticating,
  connected,
  reconnecting,
  error,
}

/// Signal quality derived from WebSocket RTT latency.
enum ConnectionQuality {
  offline,
  excellent,
  good,
  fair,
  poor,
}

extension PcConnectionPhaseX on PcConnectionPhase {
  String get label {
    switch (this) {
      case PcConnectionPhase.disconnected:
        return 'Disconnected';
      case PcConnectionPhase.discovering:
        return 'Scanning LAN';
      case PcConnectionPhase.connecting:
        return 'Connecting';
      case PcConnectionPhase.pairingRequired:
        return 'PIN Required';
      case PcConnectionPhase.authenticating:
        return 'Authenticating';
      case PcConnectionPhase.connected:
        return 'Connected';
      case PcConnectionPhase.reconnecting:
        return 'Reconnecting';
      case PcConnectionPhase.error:
        return 'Connection Error';
    }
  }

  bool get isBusy =>
      this == PcConnectionPhase.discovering ||
      this == PcConnectionPhase.connecting ||
      this == PcConnectionPhase.authenticating ||
      this == PcConnectionPhase.reconnecting;
}

ConnectionQuality qualityFromLatency(double? latencyMs, bool isConnected) {
  if (!isConnected) return ConnectionQuality.offline;
  if (latencyMs == null) return ConnectionQuality.good;
  if (latencyMs <= 15) return ConnectionQuality.excellent;
  if (latencyMs <= 45) return ConnectionQuality.good;
  if (latencyMs <= 100) return ConnectionQuality.fair;
  return ConnectionQuality.poor;
}
