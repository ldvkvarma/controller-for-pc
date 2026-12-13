import 'package:material_ui/material_ui.dart';

import '../models/connection_status.dart';
import '../models/pc_telemetry.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

/// Hero dashboard card displaying PC connection, IP, quality, battery, and quick actions.
class PcConnectionCard extends StatelessWidget {
  const PcConnectionCard({
    super.key,
    required this.phase,
    required this.hostname,
    required this.ipAddress,
    required this.wsPort,
    required this.quality,
    required this.latencyMs,
    required this.telemetry,
    required this.statusMessage,
    required this.onScanPressed,
    required this.onManualConnectPressed,
    required this.onEmergencyDisconnectPressed,
  });

  final PcConnectionPhase phase;
  final String hostname;
  final String ipAddress;
  final int wsPort;
  final ConnectionQuality quality;
  final double? latencyMs;
  final PcTelemetry? telemetry;
  final String? statusMessage;
  final VoidCallback onScanPressed;
  final VoidCallback onManualConnectPressed;
  final VoidCallback onEmergencyDisconnectPressed;

  String _batteryLabel() {
    if (phase != PcConnectionPhase.connected || telemetry == null) {
      return 'N/A';
    }
    if (!telemetry!.hasBattery) {
      return 'AC / Desktop';
    }
    final pct = telemetry!.batteryPercent!.round();
    final charging = telemetry!.powerPlugged == true ? ' (AC)' : '';
    return '$pct%$charging';
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = phase == PcConnectionPhase.connected;
    final displayHost = hostname.isNotEmpty ? hostname : 'No PC Connected';
    final displayIp = ipAddress.isNotEmpty ? '$ipAddress:$wsPort' : 'Not paired';

    return Container(
      decoration: BoxDecoration(
        gradient: AppTheme.heroGradient,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isConnected
              ? AppTheme.accentPurple.withValues(alpha: 0.65)
              : AppTheme.borderSubtle,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppTheme.accentPurple.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isConnected ? Icons.computer_rounded : Icons.desktop_windows_outlined,
                  color: AppTheme.accentPurple,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayHost,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      displayIp,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
              ConnectionStatusBadge(phase: phase),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Connection Quality',
                    child: ConnectionQualityIndicator(
                      quality: quality,
                      latencyMs: latencyMs,
                    ),
                  ),
                ),
                Container(
                  width: 1,
                  height: 30,
                  color: AppTheme.borderSubtle,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                ),
                Expanded(
                  child: _MetricTile(
                    label: 'PC Power / Battery',
                    child: Text(
                      _batteryLabel(),
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isConnected && telemetry != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _TelemetryChip(
                  icon: Icons.memory_rounded,
                  label: 'CPU ${telemetry!.cpuPercent.round()}%',
                ),
                _TelemetryChip(
                  icon: Icons.storage_rounded,
                  label: 'RAM ${telemetry!.memoryPercent.round()}%',
                ),
                _TelemetryChip(
                  icon: Icons.sports_esports_rounded,
                  label: telemetry!.xinputAvailable ? 'XInput Ready' : 'WASD Mode',
                ),
              ],
            ),
          ],
          if (statusMessage != null && statusMessage!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              statusMessage!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: phase == PcConnectionPhase.error
                        ? AppTheme.statusError
                        : AppTheme.textSecondary,
                  ),
            ),
          ],
          const SizedBox(height: 16),
          if (isConnected)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onEmergencyDisconnectPressed,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.statusError,
                  side: BorderSide(
                    color: AppTheme.statusError.withValues(alpha: 0.55),
                  ),
                ),
                icon: const Icon(Icons.power_settings_new_rounded, size: 18),
                label: const Text('Emergency Disconnect'),
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: phase.isBusy ? null : onScanPressed,
                    icon: phase == PcConnectionPhase.discovering
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.wifi_find_rounded, size: 18),
                    label: Text(
                      phase == PcConnectionPhase.discovering
                          ? 'Scanning...'
                          : 'Scan LAN',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: phase.isBusy ? null : onManualConnectPressed,
                    icon: const Icon(Icons.pin_rounded, size: 18),
                    label: const Text('Manual IP & PIN'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

class _TelemetryChip extends StatelessWidget {
  const _TelemetryChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: AppTheme.accentBlue),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppTheme.textPrimary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
