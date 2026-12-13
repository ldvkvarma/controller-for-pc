import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/mouse_input_controller.dart';
import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/touchpad_surface.dart';

/// Full wireless mouse touchpad, clicks, scroll, drag-and-drop, and sensitivity tuning.
class MouseScreen extends StatefulWidget {
  const MouseScreen({
    super.key,
    required this.onGoHome,
  });

  final VoidCallback onGoHome;

  @override
  State<MouseScreen> createState() => _MouseScreenState();
}

class _MouseScreenState extends State<MouseScreen> {
  MouseInputController? _controller;
  bool _showTuningPanel = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= MouseInputController(
      connection: context.read<ConnectionProvider>(),
      settings: context.read<SettingsProvider>(),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connection = context.watch<ConnectionProvider>();
    final settings = context.watch<SettingsProvider>();
    final controller = _controller!;
    final connected = connection.isConnected;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(
            children: [
              if (!connected)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.link_off_rounded,
                            color: AppTheme.statusWarning,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Connect to your Windows PC to enable mouse control.',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ),
                          TextButton(
                            onPressed: widget.onGoHome,
                            child: const Text('Connect'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Row(
                children: [
                  Text(
                    'Sensitivity ${settings.mouseSensitivity.toStringAsFixed(1)}x • Speed ${settings.cursorSpeed.toStringAsFixed(1)}x',
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      setState(() => _showTuningPanel = !_showTuningPanel);
                    },
                    icon: Icon(
                      _showTuningPanel ? Icons.expand_less_rounded : Icons.tune_rounded,
                      size: 18,
                    ),
                    label: Text(_showTuningPanel ? 'Hide' : 'Tune'),
                  ),
                ],
              ),
              if (_showTuningPanel)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                      child: Column(
                        children: [
                          _CompactSliderRow(
                            label: 'Sensitivity',
                            valueLabel: '${settings.mouseSensitivity.toStringAsFixed(1)}x',
                            value: settings.mouseSensitivity,
                            min: 0.3,
                            max: 5.0,
                            divisions: 47,
                            onChanged: settings.setMouseSensitivity,
                          ),
                          _CompactSliderRow(
                            label: 'Cursor Speed',
                            valueLabel: '${settings.cursorSpeed.toStringAsFixed(1)}x',
                            value: settings.cursorSpeed,
                            min: 0.5,
                            max: 2.5,
                            divisions: 20,
                            onChanged: settings.setCursorSpeed,
                          ),
                          _CompactSliderRow(
                            label: 'Scroll Speed',
                            valueLabel: '${settings.scrollSensitivity.toStringAsFixed(1)}x',
                            value: settings.scrollSensitivity,
                            min: 0.4,
                            max: 3.0,
                            divisions: 26,
                            onChanged: settings.setScrollSensitivity,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: TouchpadSurface(
                        enabled: connected,
                        isDragging: controller.isDragging,
                        onMoveDelta: controller.addMoveDelta,
                        onScrollDelta: controller.addScrollDelta,
                        onTapClick: controller.leftClick,
                        onDoubleTapClick: controller.doubleClick,
                      ),
                    ),
                    const SizedBox(width: 10),
                    VerticalScrollStrip(
                      enabled: connected,
                      onScrollDelta: (dy) => controller.addScrollDelta(0, dy),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: _MouseButton(
                      label: 'Left',
                      enabled: connected,
                      onPressed: controller.leftClick,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: _MouseButton(
                      label: controller.isDragging ? 'Drop' : 'Drag',
                      icon: controller.isDragging
                          ? Icons.lock_open_rounded
                          : Icons.pan_tool_alt_outlined,
                      highlighted: controller.isDragging,
                      enabled: connected,
                      onPressed: controller.toggleDragLock,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: _MouseButton(
                      label: '2x Click',
                      enabled: connected,
                      onPressed: controller.doubleClick,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: _MouseButton(
                      label: 'Right',
                      enabled: connected,
                      onPressed: controller.rightClick,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MouseButton extends StatelessWidget {
  const _MouseButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
    this.icon,
    this.highlighted = false,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: highlighted
              ? AppTheme.accentBlue
              : AppTheme.surfaceElevated,
          foregroundColor: AppTheme.textPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: highlighted ? AppTheme.accentBlue : AppTheme.borderSubtle,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactSliderRow extends StatelessWidget {
  const _CompactSliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: AppTheme.accentPurple,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
