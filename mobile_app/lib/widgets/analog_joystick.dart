import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Responsive virtual analog thumbstick outputting normalized [-1, 1] X/Y values.
class AnalogJoystick extends StatefulWidget {
  const AnalogJoystick({
    super.key,
    required this.label,
    required this.enabled,
    required this.onChanged,
    this.size = 148,
    this.deadzone = 0.2,
    this.accentColor = AppTheme.accentPurple,
  });

  final String label;
  final bool enabled;
  final double size;
  final double deadzone;
  final Color accentColor;

  /// Callback with normalized X in [-1, 1] (right positive) and Y in [-1, 1] (up positive).
  final void Function(double x, double y) onChanged;

  @override
  State<AnalogJoystick> createState() => _AnalogJoystickState();
}

class _AnalogJoystickState extends State<AnalogJoystick> {
  Offset _knobOffset = Offset.zero;
  bool _active = false;

  void _updateFromLocalPosition(Offset localPos) {
    final radius = widget.size / 2;
    final knobRadius = widget.size * 0.22;
    final maxTravel = radius - knobRadius;
    final center = Offset(radius, radius);

    var delta = localPos - center;
    final dist = delta.distance;
    if (dist > maxTravel && dist > 0) {
      delta = (delta / dist) * maxTravel;
    }

    setState(() {
      _knobOffset = delta;
      _active = true;
    });

    final normX = (delta.dx / maxTravel).clamp(-1.0, 1.0);
    final normY = (-delta.dy / maxTravel).clamp(-1.0, 1.0);
    widget.onChanged(normX, normY);
  }

  void _resetCenter() {
    if (_knobOffset == Offset.zero && !_active) return;
    setState(() {
      _knobOffset = Offset.zero;
      _active = false;
    });
    widget.onChanged(0.0, 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final knobSize = size * 0.44;
    final deadzoneSize = size * widget.deadzone.clamp(0.1, 0.6);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: widget.enabled
              ? (d) => _updateFromLocalPosition(d.localPosition)
              : null,
          onPanUpdate: widget.enabled
              ? (d) => _updateFromLocalPosition(d.localPosition)
              : null,
          onPanEnd: (_) => _resetCenter(),
          onPanCancel: _resetCenter,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.surfaceCharcoal,
              border: Border.all(
                color: _active ? widget.accentColor : AppTheme.borderSubtle,
                width: _active ? 2 : 1.4,
              ),
              boxShadow: _active
                  ? [
                      BoxShadow(
                        color: widget.accentColor.withValues(alpha: 0.24),
                        blurRadius: 16,
                      ),
                    ]
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _JoystickGuidePainter(
                      color: widget.accentColor.withValues(alpha: 0.16),
                    ),
                  ),
                ),
                Container(
                  width: math.max(16, deadzoneSize),
                  height: math.max(16, deadzoneSize),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppTheme.borderSubtle.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: _knobOffset,
                  child: Container(
                    width: knobSize,
                    height: knobSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          widget.accentColor.withValues(
                            alpha: widget.enabled ? 0.95 : 0.35,
                          ),
                          AppTheme.surfaceElevated,
                        ],
                      ),
                      border: Border.all(
                        color: widget.accentColor.withValues(alpha: 0.8),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: knobSize * 0.28,
                        height: knobSize * 0.28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.label,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _JoystickGuidePainter extends CustomPainter {
  const _JoystickGuidePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0;
    final cx = size.width / 2;
    final cy = size.height / 2;
    canvas.drawLine(Offset(14, cy), Offset(size.width - 14, cy), paint);
    canvas.drawLine(Offset(cx, 14), Offset(cx, size.height - 14), paint);
  }

  @override
  bool shouldRepaint(covariant _JoystickGuidePainter oldDelegate) =>
      oldDelegate.color != color;
}
