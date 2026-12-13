import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Multi-touch trackpad surface supporting 1-finger move, tap/double-tap, and 2-finger scroll.
class TouchpadSurface extends StatefulWidget {
  const TouchpadSurface({
    super.key,
    required this.enabled,
    required this.isDragging,
    required this.onMoveDelta,
    required this.onScrollDelta,
    required this.onTapClick,
    required this.onDoubleTapClick,
  });

  final bool enabled;
  final bool isDragging;
  final void Function(double dx, double dy) onMoveDelta;
  final void Function(double dx, double dy) onScrollDelta;
  final VoidCallback onTapClick;
  final VoidCallback onDoubleTapClick;

  @override
  State<TouchpadSurface> createState() => _TouchpadSurfaceState();
}

class _TouchpadSurfaceState extends State<TouchpadSurface> {
  Offset? _lastFocalPoint;
  Offset? _glowPosition;
  bool _isTwoFingerGesture = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled ? widget.onTapClick : null,
      onDoubleTap: widget.enabled ? widget.onDoubleTapClick : null,
      onScaleStart: (details) {
        if (!widget.enabled) return;
        _lastFocalPoint = details.localFocalPoint;
        _isTwoFingerGesture = details.pointerCount >= 2;
        setState(() => _glowPosition = details.localFocalPoint);
      },
      onScaleUpdate: (details) {
        if (!widget.enabled) return;
        final prev = _lastFocalPoint;
        final current = details.localFocalPoint;
        _lastFocalPoint = current;
        setState(() => _glowPosition = current);

        if (prev == null) return;
        final delta = current - prev;
        if (delta.distanceSquared < 0.01) return;

        if (details.pointerCount >= 2 || _isTwoFingerGesture) {
          _isTwoFingerGesture = true;
          widget.onScrollDelta(delta.dx, -delta.dy);
        } else {
          widget.onMoveDelta(delta.dx, delta.dy);
        }
      },
      onScaleEnd: (_) {
        _lastFocalPoint = null;
        _isTwoFingerGesture = false;
        setState(() => _glowPosition = null);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF151828),
              Color(0xFF0E101B),
            ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: widget.isDragging
                ? AppTheme.accentBlue
                : _glowPosition != null
                    ? AppTheme.accentPurple.withValues(alpha: 0.75)
                    : AppTheme.borderSubtle,
            width: widget.isDragging ? 1.8 : 1.2,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(21),
          child: Stack(
            children: [
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _TouchpadDotGridPainter()),
                ),
              ),
              if (_glowPosition != null)
                Positioned(
                  left: _glowPosition!.dx - 44,
                  top: _glowPosition!.dy - 44,
                  child: IgnorePointer(
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            (widget.isDragging
                                    ? AppTheme.accentBlue
                                    : AppTheme.accentPurple)
                                .withValues(alpha: 0.28),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.isDragging
                          ? Icons.pan_tool_alt_rounded
                          : Icons.touch_app_rounded,
                      size: 34,
                      color: widget.enabled
                          ? AppTheme.textSecondary.withValues(alpha: 0.55)
                          : AppTheme.textSecondary.withValues(alpha: 0.25),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.isDragging
                          ? 'Drag Lock Active — Slide to Drag'
                          : widget.enabled
                              ? '1 Finger: Move & Tap • 2 Fingers: Scroll'
                              : 'Connect to PC on Home Tab First',
                      style: TextStyle(
                        color: AppTheme.textSecondary.withValues(
                          alpha: widget.enabled ? 0.7 : 0.4,
                        ),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dedicated right-edge vertical scroll strip for effortless one-handed scrolling.
class VerticalScrollStrip extends StatelessWidget {
  const VerticalScrollStrip({
    super.key,
    required this.enabled,
    required this.onScrollDelta,
  });

  final bool enabled;
  final ValueChanged<double> onScrollDelta;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: enabled
          ? (details) => onScrollDelta(-details.delta.dy)
          : null,
      child: Container(
        width: 44,
        decoration: BoxDecoration(
          color: AppTheme.surfaceCharcoal,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.borderSubtle),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: EdgeInsets.only(top: 12),
              child: Icon(
                Icons.keyboard_arrow_up_rounded,
                size: 20,
                color: AppTheme.textSecondary,
              ),
            ),
            RotatedBox(
              quarterTurns: 3,
              child: Text(
                'SCROLL',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 10.5,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TouchpadDotGridPainter extends CustomPainter {
  const _TouchpadDotGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.accentPurple.withValues(alpha: 0.08)
      ..style = PaintingStyle.fill;
    const step = 24.0;
    for (var x = step; x < size.width; x += step) {
      for (var y = step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
