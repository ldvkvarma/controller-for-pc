import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/gaming_input_controller.dart';
import '../models/gaming_profile.dart';
import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/analog_joystick.dart';
import '../widgets/gamepad_controls.dart';

/// Fixed non-scrolling fullscreen gaming controller (portrait & landscape adaptive).
class GamingScreen extends StatefulWidget {
  const GamingScreen({
    super.key,
    required this.onGoHome,
  });

  final VoidCallback onGoHome;

  @override
  State<GamingScreen> createState() => _GamingScreenState();
}

class _GamingScreenState extends State<GamingScreen> {
  GamingInputController? _controller;
  bool _landscapeLocked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= GamingInputController(
      connection: context.read<ConnectionProvider>(),
      settings: context.read<SettingsProvider>(),
    );
  }

  @override
  void dispose() {
    if (_landscapeLocked) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _exitGamingMode() async {
    if (_landscapeLocked) {
      _landscapeLocked = false;
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    await _controller?.releaseAll();
    widget.onGoHome();
  }

  Future<void> _toggleLandscapeImmersive() async {
    final next = !_landscapeLocked;
    setState(() => _landscapeLocked = next);
    if (next) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  Future<void> _openProfileEditor(
    BuildContext context,
    GamingProfile initial, {
    required bool isNew,
  }) async {
    final settings = context.read<SettingsProvider>();
    final nameCtrl = TextEditingController(
      text: isNew ? '${initial.name} Copy' : initial.name,
    );
    var mode = initial.mode;
    var layout = initial.layout;
    var sensitivity = initial.sensitivity;
    var deadzone = initial.deadzone;
    final buttonMap = Map<String, String>.from(initial.buttonMap);

    const keyOptions = [
      'space', 'shift', 'ctrl', 'alt', 'enter', 'esc', 'tab',
      'w', 'a', 's', 'd', 'q', 'e', 'r', 'f', 'c', 'v', 'x', 'z',
      '1', '2', '3', '4', 'up', 'down', 'left', 'right',
    ];
    const editableButtons = [
      'a', 'b', 'x', 'y', 'lb', 'rb', 'lt', 'rt', 'start', 'select',
    ];

    final saved = await showModalBottomSheet<GamingProfile>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceCharcoal,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                18,
                18,
                18 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isNew ? 'Create Gaming Profile' : 'Edit Profile & Mapping',
                      style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Profile Name'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<GamepadMode>(
                      initialValue: mode,
                      dropdownColor: AppTheme.surfaceElevated,
                      decoration: const InputDecoration(labelText: 'Controller Mode'),
                      items: GamepadMode.values
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text(m.displayName),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (m) {
                        if (m != null) setSheetState(() => mode = m);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<GamepadLayout>(
                      initialValue: layout,
                      dropdownColor: AppTheme.surfaceElevated,
                      decoration: const InputDecoration(labelText: 'Controller Layout'),
                      items: GamepadLayout.values
                          .map(
                            (l) => DropdownMenuItem(
                              value: l,
                              child: Text(l.displayName),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (l) {
                        if (l != null) setSheetState(() => layout = l);
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Joystick Sensitivity (${sensitivity.toStringAsFixed(1)}x)',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    Slider(
                      value: sensitivity,
                      min: 0.4,
                      max: 2.5,
                      divisions: 21,
                      onChanged: (v) => setSheetState(() => sensitivity = v),
                    ),
                    Text(
                      'Deadzone (${(deadzone * 100).round()}%)',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    Slider(
                      value: deadzone,
                      min: 0.08,
                      max: 0.50,
                      divisions: 21,
                      onChanged: (v) => setSheetState(() => deadzone = v),
                    ),
                    if (mode == GamepadMode.wasd) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Custom WASD Key Mapping',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: editableButtons.map((btn) {
                          final currentKey = buttonMap[btn] ?? 'space';
                          return SizedBox(
                            width: 150,
                            child: DropdownButtonFormField<String>(
                              initialValue: keyOptions.contains(currentKey)
                                  ? currentKey
                                  : 'space',
                              dropdownColor: AppTheme.surfaceElevated,
                              decoration: InputDecoration(
                                labelText: btn.toUpperCase(),
                                isDense: true,
                              ),
                              items: keyOptions
                                  .map(
                                    (k) => DropdownMenuItem(
                                      value: k,
                                      child: Text(k.toUpperCase()),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: (val) {
                                if (val != null) {
                                  setSheetState(() => buttonMap[btn] = val);
                                }
                              },
                            ),
                          );
                        }).toList(growable: false),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () {
                          final cleanName = nameCtrl.text.trim();
                          Navigator.of(ctx).pop(
                            GamingProfile(
                              id: isNew
                                  ? 'gp_${DateTime.now().millisecondsSinceEpoch}'
                                  : initial.id,
                              name: cleanName.isEmpty ? 'Custom Profile' : cleanName,
                              mode: mode,
                              layout: layout,
                              sensitivity: double.parse(sensitivity.toStringAsFixed(2)),
                              deadzone: double.parse(deadzone.toStringAsFixed(2)),
                              buttonMap: buttonMap,
                            ),
                          );
                        },
                        child: const Text('Save Profile'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    if (saved != null && mounted) {
      await settings.upsertGamingProfile(saved);
      await _controller?.syncProfile(saved, force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final connection = context.watch<ConnectionProvider>();
    final settings = context.watch<SettingsProvider>();
    final controller = _controller!;
    final profile = settings.activeGamingProfile;
    final connected = connection.isConnected;
    final xinputAvailable = connection.telemetry?.xinputAvailable ?? false;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
          child: Column(
            children: [
              _buildTopHeader(
                context: context,
                controller: controller,
                settings: settings,
                profile: profile,
                connected: connected,
                xinputAvailable: xinputAvailable,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isLandscape =
                        constraints.maxWidth > constraints.maxHeight;
                    return isLandscape
                        ? _buildLandscapeDeck(
                            constraints: constraints,
                            controller: controller,
                            profile: profile,
                            connected: connected,
                          )
                        : _buildPortraitDeck(
                            constraints: constraints,
                            controller: controller,
                            profile: profile,
                            connected: connected,
                          );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopHeader({
    required BuildContext context,
    required GamingInputController controller,
    required SettingsProvider settings,
    required GamingProfile profile,
    required bool connected,
    required bool xinputAvailable,
  }) {
    final statusText = !connected
        ? 'Offline'
        : profile.mode == GamepadMode.xinput
            ? (xinputAvailable ? 'Xbox 360 XInput Active' : 'WASD Fallback')
            : 'WASD Keyboard Emulation';

    final statusColor = !connected
        ? AppTheme.statusWarning
        : (profile.mode == GamepadMode.xinput && xinputAvailable)
            ? AppTheme.statusSuccess
            : AppTheme.accentPurple;

    return LayoutBuilder(
      builder: (context, headerConstraints) {
        final isWide = headerConstraints.maxWidth >= 540;
        final profileDropdown = DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: profile.id,
            isDense: true,
            isExpanded: true,
            dropdownColor: AppTheme.surfaceElevated,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            items: settings.gamingProfiles
                .map(
                  (p) => DropdownMenuItem(
                    value: p.id,
                    child: Text(
                      p.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(growable: false),
            onChanged: (id) async {
              if (id == null) return;
              await settings.selectGamingProfile(id);
              await controller.syncProfile(
                settings.activeGamingProfile,
                force: true,
              );
            },
          ),
        );

        final statusPill = GestureDetector(
          onTap: connected ? null : _exitGamingMode,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: statusColor,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );

        final releaseBtn = TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(0, 28),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: connected ? controller.releaseAll : null,
          child: const Text('Release All', style: TextStyle(fontSize: 11.5)),
        );

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: AppTheme.surfaceCharcoal,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderSubtle),
          ),
          child: isWide
              ? Row(
                  children: [
                    IconButton(
                      tooltip: 'Exit Gaming',
                      visualDensity: VisualDensity.compact,
                      onPressed: _exitGamingMode,
                      icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    ),
                    Expanded(child: profileDropdown),
                    const SizedBox(width: 6),
                    statusPill,
                    IconButton(
                      tooltip: 'Edit Profile',
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          _openProfileEditor(context, profile, isNew: false),
                      icon: const Icon(Icons.tune_rounded, size: 19),
                    ),
                    IconButton(
                      tooltip: 'New Profile',
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          _openProfileEditor(context, profile, isNew: true),
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 19),
                    ),
                    IconButton(
                      tooltip: _landscapeLocked
                          ? 'Unlock Rotation'
                          : 'Landscape Fullscreen',
                      visualDensity: VisualDensity.compact,
                      onPressed: _toggleLandscapeImmersive,
                      icon: Icon(
                        _landscapeLocked
                            ? Icons.fullscreen_exit_rounded
                            : Icons.screen_rotation_rounded,
                        size: 19,
                      ),
                    ),
                    releaseBtn,
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Exit Gaming',
                          visualDensity: VisualDensity.compact,
                          onPressed: _exitGamingMode,
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                        ),
                        Expanded(child: profileDropdown),
                        IconButton(
                          tooltip: 'Edit Profile',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              _openProfileEditor(context, profile, isNew: false),
                          icon: const Icon(Icons.tune_rounded, size: 19),
                        ),
                        IconButton(
                          tooltip: 'New Profile',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              _openProfileEditor(context, profile, isNew: true),
                          icon: const Icon(
                            Icons.add_circle_outline_rounded,
                            size: 19,
                          ),
                        ),
                        IconButton(
                          tooltip: _landscapeLocked
                              ? 'Unlock Rotation'
                              : 'Landscape Fullscreen',
                          visualDensity: VisualDensity.compact,
                          onPressed: _toggleLandscapeImmersive,
                          icon: Icon(
                            _landscapeLocked
                                ? Icons.fullscreen_exit_rounded
                                : Icons.screen_rotation_rounded,
                            size: 19,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 4, 2),
                      child: Row(
                        children: [
                          Flexible(flex: 3, child: statusPill),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: Text(
                              profile.layout.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          releaseBtn,
                        ],
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildPortraitDeck({
    required BoxConstraints constraints,
    required GamingInputController controller,
    required GamingProfile profile,
    required bool connected,
  }) {
    final showHints = profile.mode == GamepadMode.wasd;
    const triggerHeight = 40.0;
    const systemHeight = 40.0;
    const spacing = 16.0;
    final bodyH = math.max(
      200.0,
      constraints.maxHeight - triggerHeight - systemHeight - spacing,
    );
    final bodyW = constraints.maxWidth;

    final leftLabel = profile.mode == GamepadMode.xinput
        ? 'Left Stick (Xbox)'
        : 'Left Stick (WASD)';
    final rightLabel = profile.mode == GamepadMode.xinput
        ? 'Right Stick (Xbox)'
        : 'Right Stick (Look)';

    Widget centerDeck;
    if (profile.layout == GamepadLayout.arcade) {
      final stickSize = math.min(bodyW * 0.44, math.min(bodyH * 0.72, 160.0));
      final btnSize = math.min(bodyW * 0.135, math.min(bodyH * 0.22, 52.0));
      centerDeck = Center(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            AnalogJoystick(
              label: leftLabel,
              size: stickSize,
              deadzone: profile.deadzone,
              enabled: connected,
              onChanged: (x, y) => controller.setLeftStick(x, y, profile),
            ),
            GamepadFaceButtons(
              enabled: connected,
              showKeyHints: showHints,
              buttonMap: profile.buttonMap,
              isPressed: controller.isPressed,
              onButtonChanged: controller.setButton,
              buttonSize: btnSize,
            ),
          ],
        ),
      );
    } else if (profile.layout == GamepadLayout.compact) {
      final topH = bodyH * 0.54;
      final botH = bodyH * 0.42;
      final stickSize = math.min(bodyW * 0.42, math.min(topH * 0.76, 144.0));
      final btnSize = math.min(bodyW * 0.125, math.min(topH * 0.27, 46.0));
      final dpadSize = math.min(bodyW * 0.36, math.min(botH * 0.88, 128.0));
      centerDeck = Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              AnalogJoystick(
                label: leftLabel,
                size: stickSize,
                deadzone: profile.deadzone,
                enabled: connected,
                onChanged: (x, y) => controller.setLeftStick(x, y, profile),
              ),
              GamepadFaceButtons(
                enabled: connected,
                showKeyHints: showHints,
                buttonMap: profile.buttonMap,
                isPressed: controller.isPressed,
                onButtonChanged: controller.setButton,
                buttonSize: btnSize,
              ),
            ],
          ),
          GamepadDpad(
            size: dpadSize,
            enabled: connected,
            isPressed: controller.isPressed,
            onButtonChanged: controller.setButton,
          ),
        ],
      );
    } else {
      final halfH = (bodyH - 8) / 2;
      final leftStickSize = math.min(bodyW * 0.41, math.min(halfH * 0.76, 140.0));
      final btnSize = math.min(bodyW * 0.125, math.min(halfH * 0.27, 46.0));
      final dpadSize = math.min(bodyW * 0.36, math.min(halfH * 0.85, 126.0));
      final rightStickSize = math.min(bodyW * 0.38, math.min(halfH * 0.74, 130.0));

      centerDeck = Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              AnalogJoystick(
                label: leftLabel,
                size: leftStickSize,
                deadzone: profile.deadzone,
                enabled: connected,
                onChanged: (x, y) => controller.setLeftStick(x, y, profile),
              ),
              GamepadFaceButtons(
                enabled: connected,
                showKeyHints: showHints,
                buttonMap: profile.buttonMap,
                isPressed: controller.isPressed,
                onButtonChanged: controller.setButton,
                buttonSize: btnSize,
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              GamepadDpad(
                size: dpadSize,
                enabled: connected,
                isPressed: controller.isPressed,
                onButtonChanged: controller.setButton,
              ),
              AnalogJoystick(
                label: rightLabel,
                size: rightStickSize,
                deadzone: profile.deadzone,
                accentColor: AppTheme.accentBlue,
                enabled: connected,
                onChanged: (x, y) => controller.setRightStick(x, y, profile),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      children: [
        _buildShoulderRow(controller, profile, connected, height: triggerHeight),
        const SizedBox(height: 8),
        Expanded(child: centerDeck),
        const SizedBox(height: 8),
        _buildStartSelectRow(controller, profile, connected, height: systemHeight),
      ],
    );
  }

  Widget _buildLandscapeDeck({
    required BoxConstraints constraints,
    required GamingInputController controller,
    required GamingProfile profile,
    required bool connected,
  }) {
    final showHints = profile.mode == GamepadMode.wasd;
    const topBarHeight = 40.0;
    final bodyH = math.max(160.0, constraints.maxHeight - topBarHeight - 8);
    final halfW = (constraints.maxWidth - 20) / 2;

    final leftLabel = profile.mode == GamepadMode.xinput
        ? 'Left Stick (Xbox)'
        : 'Left Stick (WASD)';
    final rightLabel = profile.mode == GamepadMode.xinput
        ? 'Right Stick (Xbox)'
        : 'Right Stick (Look)';

    final stickSize = math.min(halfW * 0.44, math.min(bodyH * 0.68, 138.0));
    final dpadSize = math.min(halfW * 0.40, math.min(bodyH * 0.68, 120.0));
    final faceBtnSize = math.min(halfW * 0.14, math.min(bodyH * 0.24, 46.0));

    return Column(
      children: [
        SizedBox(
          height: topBarHeight,
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: _buildTriggerButton('lt', controller, profile, connected, topBarHeight),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: _buildTriggerButton('lb', controller, profile, connected, topBarHeight),
              ),
              const SizedBox(width: 8),
              GamepadHoldButton(
                label: 'L3',
                width: 44,
                height: topBarHeight,
                isCircle: false,
                accentColor: AppTheme.accentBlue,
                enabled: connected,
                pressed: controller.isPressed('ls'),
                onChanged: (p) => controller.setButton('ls', p),
              ),
              const SizedBox(width: 6),
              GamepadHoldButton(
                label: 'SELECT',
                width: 68,
                height: topBarHeight,
                isCircle: false,
                accentColor: AppTheme.textSecondary,
                enabled: connected,
                pressed: controller.isPressed('select'),
                onChanged: (p) => controller.setButton('select', p),
              ),
              const SizedBox(width: 6),
              GamepadHoldButton(
                label: 'START',
                width: 68,
                height: topBarHeight,
                isCircle: false,
                accentColor: AppTheme.accentPurple,
                enabled: connected,
                pressed: controller.isPressed('start'),
                onChanged: (p) => controller.setButton('start', p),
              ),
              const SizedBox(width: 6),
              GamepadHoldButton(
                label: 'R3',
                width: 44,
                height: topBarHeight,
                isCircle: false,
                accentColor: AppTheme.accentBlue,
                enabled: connected,
                pressed: controller.isPressed('rs'),
                onChanged: (p) => controller.setButton('rs', p),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _buildTriggerButton('rb', controller, profile, connected, topBarHeight),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: _buildTriggerButton('rt', controller, profile, connected, topBarHeight),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    AnalogJoystick(
                      label: leftLabel,
                      size: stickSize,
                      deadzone: profile.deadzone,
                      enabled: connected,
                      onChanged: (x, y) => controller.setLeftStick(x, y, profile),
                    ),
                    if (profile.layout != GamepadLayout.arcade)
                      GamepadDpad(
                        size: dpadSize,
                        enabled: connected,
                        isPressed: controller.isPressed,
                        onButtonChanged: controller.setButton,
                      ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: bodyH * 0.6,
                color: AppTheme.borderSubtle,
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (profile.layout == GamepadLayout.standard)
                      AnalogJoystick(
                        label: rightLabel,
                        size: stickSize * 0.92,
                        deadzone: profile.deadzone,
                        accentColor: AppTheme.accentBlue,
                        enabled: connected,
                        onChanged: (x, y) => controller.setRightStick(x, y, profile),
                      ),
                    GamepadFaceButtons(
                      enabled: connected,
                      showKeyHints: showHints,
                      buttonMap: profile.buttonMap,
                      isPressed: controller.isPressed,
                      onButtonChanged: controller.setButton,
                      buttonSize: faceBtnSize,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildShoulderRow(
    GamingInputController controller,
    GamingProfile profile,
    bool connected, {
    required double height,
  }) {
    const triggers = ['lt', 'lb', 'rb', 'rt'];
    return SizedBox(
      height: height,
      child: Row(
        children: triggers.map((btn) {
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _buildTriggerButton(btn, controller, profile, connected, height),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }

  Widget _buildTriggerButton(
    String btn,
    GamingInputController controller,
    GamingProfile profile,
    bool connected,
    double height,
  ) {
    final showHints = profile.mode == GamepadMode.wasd;
    return GamepadHoldButton(
      label: btn.toUpperCase(),
      subLabel: showHints ? profile.buttonMap[btn] : null,
      height: height,
      width: double.infinity,
      isCircle: false,
      accentColor: btn.endsWith('t') ? AppTheme.accentBlue : AppTheme.accentPurple,
      enabled: connected,
      pressed: controller.isPressed(btn),
      onChanged: (p) => controller.setButton(btn, p),
    );
  }

  Widget _buildStartSelectRow(
    GamingInputController controller,
    GamingProfile profile,
    bool connected, {
    required double height,
  }) {
    final showHints = profile.mode == GamepadMode.wasd;
    return SizedBox(
      height: height,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GamepadHoldButton(
            label: 'L3',
            width: 54,
            height: height,
            isCircle: false,
            accentColor: AppTheme.accentBlue,
            enabled: connected,
            pressed: controller.isPressed('ls'),
            onChanged: (p) => controller.setButton('ls', p),
          ),
          const SizedBox(width: 10),
          GamepadHoldButton(
            label: 'SELECT',
            subLabel: showHints ? profile.buttonMap['select'] : null,
            width: 92,
            height: height,
            isCircle: false,
            accentColor: AppTheme.textSecondary,
            enabled: connected,
            pressed: controller.isPressed('select'),
            onChanged: (p) => controller.setButton('select', p),
          ),
          const SizedBox(width: 10),
          GamepadHoldButton(
            label: 'START',
            subLabel: showHints ? profile.buttonMap['start'] : null,
            width: 92,
            height: height,
            isCircle: false,
            accentColor: AppTheme.accentPurple,
            enabled: connected,
            pressed: controller.isPressed('start'),
            onChanged: (p) => controller.setButton('start', p),
          ),
          const SizedBox(width: 10),
          GamepadHoldButton(
            label: 'R3',
            width: 54,
            height: height,
            isCircle: false,
            accentColor: AppTheme.accentBlue,
            enabled: connected,
            pressed: controller.isPressed('rs'),
            onChanged: (p) => controller.setButton('rs', p),
          ),
        ],
      ),
    );
  }
}
