import 'package:material_ui/material_ui.dart';

import '../models/connection_status.dart';
import '../theme/app_theme.dart';

/// Animated connection state pill with live pulsing indicator.
class ConnectionStatusBadge extends StatefulWidget {
  const ConnectionStatusBadge({
    super.key,
    required this.phase,
    this.compact = false,
  });

  final PcConnectionPhase phase;
  final bool compact;

  @override
  State<ConnectionStatusBadge> createState() => _ConnectionStatusBadgeState();
}

class _ConnectionStatusBadgeState extends State<ConnectionStatusBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant ConnectionStatusBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase) {
      _syncPulse();
    }
  }

  void _syncPulse() {
    final shouldPulse =
        widget.phase == PcConnectionPhase.connected || widget.phase.isBusy;
    if (shouldPulse) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      _pulseController.stop();
      _pulseController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Color _colorForPhase() {
    switch (widget.phase) {
      case PcConnectionPhase.connected:
        return AppTheme.statusSuccess;
      case PcConnectionPhase.discovering:
      case PcConnectionPhase.connecting:
      case PcConnectionPhase.authenticating:
      case PcConnectionPhase.reconnecting:
      case PcConnectionPhase.pairingRequired:
        return AppTheme.statusWarning;
      case PcConnectionPhase.error:
        return AppTheme.statusError;
      case PcConnectionPhase.disconnected:
        return AppTheme.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = _colorForPhase();
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 10 : 12,
        vertical: widget.compact ? 5 : 6,
      ),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tone.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: Tween<double>(begin: 0.4, end: 1.0).animate(_pulseController),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: tone,
                shape: BoxShape.circle,
                boxShadow: widget.phase == PcConnectionPhase.connected
                    ? [
                        BoxShadow(
                          color: tone.withValues(alpha: 0.65),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            widget.phase.label,
            style: TextStyle(
              color: tone,
              fontSize: widget.compact ? 11.5 : 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Visual signal bars and label for LAN connection quality.
class ConnectionQualityIndicator extends StatelessWidget {
  const ConnectionQualityIndicator({
    super.key,
    required this.quality,
    this.latencyMs,
  });

  final ConnectionQuality quality;
  final double? latencyMs;

  int _activeBars() {
    switch (quality) {
      case ConnectionQuality.excellent:
        return 4;
      case ConnectionQuality.good:
        return 3;
      case ConnectionQuality.fair:
        return 2;
      case ConnectionQuality.poor:
        return 1;
      case ConnectionQuality.offline:
        return 0;
    }
  }

  String _label() {
    if (quality == ConnectionQuality.offline) return 'Offline';
    final rtt = latencyMs != null ? ' (${latencyMs!.round()} ms)' : '';
    switch (quality) {
      case ConnectionQuality.excellent:
        return 'Excellent$rtt';
      case ConnectionQuality.good:
        return 'Good$rtt';
      case ConnectionQuality.fair:
        return 'Fair$rtt';
      case ConnectionQuality.poor:
        return 'Weak$rtt';
      case ConnectionQuality.offline:
        return 'Offline';
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _activeBars();
    final activeColor = active >= 3
        ? AppTheme.statusSuccess
        : active == 2
            ? AppTheme.statusWarning
            : active == 1
                ? AppTheme.statusError
                : AppTheme.textSecondary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(4, (index) {
            final barLit = index < active;
            return Container(
              width: 3.5,
              height: 6.0 + (index * 3.0),
              margin: const EdgeInsets.only(right: 2),
              decoration: BoxDecoration(
                color: barLit ? activeColor : AppTheme.borderSubtle,
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        ),
        const SizedBox(width: 6),
        Text(
          _label(),
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
