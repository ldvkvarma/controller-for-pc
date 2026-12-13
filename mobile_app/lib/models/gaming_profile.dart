/// Emulation backend selected for the virtual gaming controller.
enum GamepadMode {
  wasd,
  xinput,
}

/// Configurable visual layout preset for the mobile gaming controller.
enum GamepadLayout {
  standard,
  arcade,
  compact,
}

extension GamepadModeX on GamepadMode {
  String get wireName => this == GamepadMode.xinput ? 'xinput' : 'wasd';

  String get displayName => this == GamepadMode.xinput
      ? 'Virtual Xbox (XInput)'
      : 'WASD Keyboard Emulation';
}

extension GamepadLayoutX on GamepadLayout {
  String get displayName {
    switch (this) {
      case GamepadLayout.standard:
        return 'Standard Dual';
      case GamepadLayout.arcade:
        return 'Arcade Action';
      case GamepadLayout.compact:
        return 'Compact Stick';
    }
  }
}

/// Persisted gaming profile storing mode, layout, stick tuning, and custom key map.
class GamingProfile {
  const GamingProfile({
    required this.id,
    required this.name,
    required this.mode,
    required this.layout,
    this.sensitivity = 1.0,
    this.deadzone = 0.22,
    this.buttonMap = defaultButtonMap,
  });

  final String id;
  final String name;
  final GamepadMode mode;
  final GamepadLayout layout;
  final double sensitivity;
  final double deadzone;
  final Map<String, String> buttonMap;

  static const Map<String, String> defaultButtonMap = {
    'a': 'space',
    'b': 'c',
    'x': 'r',
    'y': 'e',
    'lb': 'q',
    'rb': 'f',
    'lt': 'shift',
    'rt': 'enter',
    'start': 'esc',
    'select': 'tab',
    'dpad_up': 'up',
    'dpad_down': 'down',
    'dpad_left': 'left',
    'dpad_right': 'right',
  };

  static const List<GamingProfile> builtInProfiles = [
    GamingProfile(
      id: 'fps_wasd',
      name: 'FPS / Action (WASD)',
      mode: GamepadMode.wasd,
      layout: GamepadLayout.standard,
      sensitivity: 1.1,
      deadzone: 0.22,
      buttonMap: defaultButtonMap,
    ),
    GamingProfile(
      id: 'racing_wasd',
      name: 'Racing / Arcade (WASD)',
      mode: GamepadMode.wasd,
      layout: GamepadLayout.arcade,
      sensitivity: 1.2,
      deadzone: 0.20,
      buttonMap: {
        'a': 'space',
        'b': 'shift',
        'x': 'r',
        'y': 'c',
        'lb': 'q',
        'rb': 'f',
        'lt': 's',
        'rt': 'w',
        'start': 'esc',
        'select': 'tab',
        'dpad_up': 'up',
        'dpad_down': 'down',
        'dpad_left': 'left',
        'dpad_right': 'right',
      },
    ),
    GamingProfile(
      id: 'xbox_standard',
      name: 'Xbox 360 Virtual Pad',
      mode: GamepadMode.xinput,
      layout: GamepadLayout.standard,
      sensitivity: 1.0,
      deadzone: 0.12,
      buttonMap: defaultButtonMap,
    ),
  ];

  GamingProfile copyWith({
    String? name,
    GamepadMode? mode,
    GamepadLayout? layout,
    double? sensitivity,
    double? deadzone,
    Map<String, String>? buttonMap,
  }) {
    return GamingProfile(
      id: id,
      name: name ?? this.name,
      mode: mode ?? this.mode,
      layout: layout ?? this.layout,
      sensitivity: sensitivity ?? this.sensitivity,
      deadzone: deadzone ?? this.deadzone,
      buttonMap: buttonMap ?? this.buttonMap,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mode': mode.wireName,
        'layout': layout.name,
        'sensitivity': sensitivity,
        'deadzone': deadzone,
        'buttonMap': buttonMap,
      };

  factory GamingProfile.fromJson(Map<String, dynamic> json) {
    final modeRaw = json['mode'] as String? ?? 'wasd';
    final layoutRaw = json['layout'] as String? ?? 'standard';
    final rawMap = json['buttonMap'] as Map<String, dynamic>? ?? const {};
    final parsedMap = <String, String>{
      ...defaultButtonMap,
      for (final entry in rawMap.entries) entry.key: entry.value.toString(),
    };

    return GamingProfile(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Custom Profile',
      mode: modeRaw == 'xinput' ? GamepadMode.xinput : GamepadMode.wasd,
      layout: GamepadLayout.values.firstWhere(
        (e) => e.name == layoutRaw,
        orElse: () => GamepadLayout.standard,
      ),
      sensitivity: (json['sensitivity'] as num?)?.toDouble() ?? 1.0,
      deadzone: (json['deadzone'] as num?)?.toDouble() ?? 0.22,
      buttonMap: parsedMap,
    );
  }
}
