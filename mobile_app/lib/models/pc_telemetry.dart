/// Live Windows host telemetry returned by the Python server.
class PcTelemetry {
  const PcTelemetry({
    required this.hostname,
    required this.os,
    required this.lanIps,
    required this.cpuPercent,
    required this.memoryPercent,
    required this.xinputAvailable,
    required this.uptimeSec,
    this.batteryPercent,
    this.powerPlugged,
    this.latencyMs,
  });

  final String hostname;
  final String os;
  final List<String> lanIps;
  final double cpuPercent;
  final double memoryPercent;
  final bool xinputAvailable;
  final int uptimeSec;
  final double? batteryPercent;
  final bool? powerPlugged;
  final double? latencyMs;

  bool get hasBattery => batteryPercent != null;

  factory PcTelemetry.fromJson(Map<String, dynamic> json) {
    final battery = json['battery'] as Map<String, dynamic>?;
    return PcTelemetry(
      hostname: json['hostname'] as String? ?? 'Windows PC',
      os: json['os'] as String? ?? 'Windows 11',
      lanIps: (json['lan_ips'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      cpuPercent: (json['cpu_percent'] as num?)?.toDouble() ?? 0.0,
      memoryPercent: (json['memory_percent'] as num?)?.toDouble() ?? 0.0,
      xinputAvailable: json['xinput_available'] as bool? ?? false,
      uptimeSec: (json['uptime_sec'] as num?)?.toInt() ?? 0,
      batteryPercent: (battery?['percent'] as num?)?.toDouble(),
      powerPlugged: battery?['power_plugged'] as bool?,
      latencyMs: (json['latency_ms'] as num?)?.toDouble(),
    );
  }
}
