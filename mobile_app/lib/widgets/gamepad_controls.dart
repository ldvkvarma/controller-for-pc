import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Press-and-release tactile gamepad button using raw pointer events for zero tap delay.
class GamepadHoldButton extends StatelessWidget {
  const GamepadHoldButton({
    super.key,
    required this.label,
    required this.enabled,
    required this.pressed,
    required this.onChanged,
    this.subLabel,
    this.accentColor = AppTheme.accentPurple,
    this.width = 52,
    this.height = 52,
    this.isCircle = true,
  });

  final String label;
  final String? subLabel;
  final bool enabled;
  final bool pressed;
  final ValueChanged<bool> onChanged;
  final Color accentColor;
  final double width;
  final double height;
  final bool isCircle;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: enabled ? (_) => onChanged(true) : null,
      onPointerUp: enabled ? (_) => onChanged(false) : null,
      onPointerCancel: enabled ? (_) => onChanged(false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 80),
        width: width,
        height: height,
        decoration: BoxDecoration(
          shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: isCircle ? null : BorderRadius.circular(14),
          color: pressed
              ? accentColor.withValues(alpha: 0.85)
              : AppTheme.surfaceElevated,
          border: Border.all(
            color: pressed ? accentColor : accentColor.withValues(alpha: 0.5),
            width: pressed ? 2 : 1.3,
          ),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: enabled ? AppTheme.textPrimary : AppTheme.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      height: 1.1,
                    ),
                  ),
                  if (subLabel != null && subLabel!.isNotEmpty)
                    Text(
                      subLabel!.toUpperCase(),
                      style: TextStyle(
                        color: pressed ? Colors.white : AppTheme.textSecondary,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 4-way tactile D-pad widget.
class GamepadDpad extends StatelessWidget {
  const GamepadDpad({
    super.key,
    required this.enabled,
    required this.isPressed,
    required this.onButtonChanged,
    this.size = 128,
  });

  final bool enabled;
  final bool Function(String btn) isPressed;
  final void Function(String btn, bool pressed) onButtonChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final btnW = size * 0.32;
    final btnH = size * 0.30;
    final gap = size * 0.03;

    return SizedBox(
      width: size,
      height: size,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GamepadHoldButton(
            label: '▲',
            width: btnW,
            height: btnH,
            isCircle: false,
            accentColor: AppTheme.accentBlue,
            enabled: enabled,
            pressed: isPressed('dpad_up'),
            onChanged: (p) => onButtonChanged('dpad_up', p),
          ),
          SizedBox(height: gap),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GamepadHoldButton(
                label: '◀',
                width: btnW,
                height: btnH,
                isCircle: false,
                accentColor: AppTheme.accentBlue,
                enabled: enabled,
                pressed: isPressed('dpad_left'),
                onChanged: (p) => onButtonChanged('dpad_left', p),
              ),
              SizedBox(width: btnW),
              GamepadHoldButton(
                label: '▶',
                width: btnW,
                height: btnH,
                isCircle: false,
                accentColor: AppTheme.accentBlue,
                enabled: enabled,
                pressed: isPressed('dpad_right'),
                onChanged: (p) => onButtonChanged('dpad_right', p),
              ),
            ],
          ),
          SizedBox(height: gap),
          GamepadHoldButton(
            label: '▼',
            width: btnW,
            height: btnH,
            isCircle: false,
            accentColor: AppTheme.accentBlue,
            enabled: enabled,
            pressed: isPressed('dpad_down'),
            onChanged: (p) => onButtonChanged('dpad_down', p),
          ),
        ],
      ),
    );
  }
}

/// Xbox-style A/B/X/Y diamond cluster with optional mapped key badges.
class GamepadFaceButtons extends StatelessWidget {
  const GamepadFaceButtons({
    super.key,
    required this.enabled,
    required this.showKeyHints,
    required this.buttonMap,
    required this.isPressed,
    required this.onButtonChanged,
    this.buttonSize = 50,
  });

  final bool enabled;
  final bool showKeyHints;
  final Map<String, String> buttonMap;
  final bool Function(String btn) isPressed;
  final void Function(String btn, bool pressed) onButtonChanged;
  final double buttonSize;

  @override
  Widget build(BuildContext context) {
    final boxSize = (buttonSize * 2.85);
    return SizedBox(
      width: boxSize,
      height: boxSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: GamepadHoldButton(
              label: 'Y',
              subLabel: showKeyHints ? buttonMap['y'] : null,
              accentColor: const Color(0xFFF59E0B),
              width: buttonSize,
              height: buttonSize,
              enabled: enabled,
              pressed: isPressed('y'),
              onChanged: (p) => onButtonChanged('y', p),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: GamepadHoldButton(
              label: 'X',
              subLabel: showKeyHints ? buttonMap['x'] : null,
              accentColor: AppTheme.accentBlue,
              width: buttonSize,
              height: buttonSize,
              enabled: enabled,
              pressed: isPressed('x'),
              onChanged: (p) => onButtonChanged('x', p),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: GamepadHoldButton(
              label: 'B',
              subLabel: showKeyHints ? buttonMap['b'] : null,
              accentColor: AppTheme.statusError,
              width: buttonSize,
              height: buttonSize,
              enabled: enabled,
              pressed: isPressed('b'),
              onChanged: (p) => onButtonChanged('b', p),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: GamepadHoldButton(
              label: 'A',
              subLabel: showKeyHints ? buttonMap['a'] : null,
              accentColor: AppTheme.statusSuccess,
              width: buttonSize,
              height: buttonSize,
              enabled: enabled,
              pressed: isPressed('a'),
              onChanged: (p) => onButtonChanged('a', p),
            ),
          ),
        ],
      ),
    );
  }
}
