/// A Windows PC discovered via UDP LAN broadcast or added manually.
class DiscoveredPc {
  const DiscoveredPc({
    required this.hostname,
    required this.ipAddress,
    required this.wsPort,
    required this.useTls,
    required this.certFingerprint,
    this.pairingActive = false,
    this.allIps = const [],
  });

  final String hostname;
  final String ipAddress;
  final int wsPort;
  final bool useTls;
  final String certFingerprint;
  final bool pairingActive;
  final List<String> allIps;

  factory DiscoveredPc.fromOfferJson(
    Map<String, dynamic> json,
    String sourceIp,
  ) {
    final rawIps = (json['lan_ips'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .where((ip) => ip.isNotEmpty)
        .toList(growable: false);

    return DiscoveredPc(
      hostname: (json['hostname'] as String?)?.trim().isNotEmpty == true
          ? (json['hostname'] as String).trim()
          : 'Windows PC',
      ipAddress: sourceIp,
      wsPort: (json['ws_port'] as num?)?.toInt() ?? 8765,
      useTls: json['tls'] as bool? ?? true,
      certFingerprint: (json['cert_fingerprint'] as String?) ?? '',
      pairingActive: json['pairing_active'] as bool? ?? false,
      allIps: rawIps.isNotEmpty ? rawIps : [sourceIp],
    );
  }
}

/// Persisted paired PC profile (token and fingerprint live in SecureStorage).
class TrustedPcRecord {
  const TrustedPcRecord({
    required this.deviceId,
    required this.hostname,
    required this.ipAddress,
    required this.wsPort,
    required this.useTls,
    required this.pairedAtIso,
  });

  final String deviceId;
  final String hostname;
  final String ipAddress;
  final int wsPort;
  final bool useTls;
  final String pairedAtIso;

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'hostname': hostname,
        'ipAddress': ipAddress,
        'wsPort': wsPort,
        'useTls': useTls,
        'pairedAtIso': pairedAtIso,
      };

  factory TrustedPcRecord.fromJson(Map<String, dynamic> json) {
    return TrustedPcRecord(
      deviceId: json['deviceId'] as String? ?? '',
      hostname: json['hostname'] as String? ?? 'Windows PC',
      ipAddress: json['ipAddress'] as String? ?? '',
      wsPort: (json['wsPort'] as num?)?.toInt() ?? 8765,
      useTls: json['useTls'] as bool? ?? true,
      pairedAtIso: json['pairedAtIso'] as String? ?? '',
    );
  }

  TrustedPcRecord copyWith({
    String? hostname,
    String? ipAddress,
    int? wsPort,
    bool? useTls,
  }) {
    return TrustedPcRecord(
      deviceId: deviceId,
      hostname: hostname ?? this.hostname,
      ipAddress: ipAddress ?? this.ipAddress,
      wsPort: wsPort ?? this.wsPort,
      useTls: useTls ?? this.useTls,
      pairedAtIso: pairedAtIso,
    );
  }
}
