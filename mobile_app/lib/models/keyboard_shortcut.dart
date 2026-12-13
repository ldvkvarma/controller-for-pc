/// Represents a Windows or user-defined keyboard shortcut combo.
class KeyboardShortcut {
  const KeyboardShortcut({
    required this.id,
    required this.label,
    required this.keys,
    this.isBuiltIn = false,
  });

  final String id;
  final String label;
  final List<String> keys;
  final bool isBuiltIn;

  String get displayCombo => keys.map((k) => k.toUpperCase()).join(' + ');

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'keys': keys,
      };

  factory KeyboardShortcut.fromJson(Map<String, dynamic> json) {
    return KeyboardShortcut(
      id: json['id'] as String? ?? '',
      label: json['label'] as String? ?? 'Shortcut',
      keys: (json['keys'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .where((k) => k.isNotEmpty)
          .toList(growable: false),
      isBuiltIn: false,
    );
  }

  static const List<KeyboardShortcut> builtInWindowsShortcuts = [
    KeyboardShortcut(
      id: 'win_d',
      label: 'Show Desktop',
      keys: ['win', 'd'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'win_e',
      label: 'File Explorer',
      keys: ['win', 'e'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'alt_tab',
      label: 'Switch Window',
      keys: ['alt', 'tab'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'alt_f4',
      label: 'Close App',
      keys: ['alt', 'f4'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'ctrl_c',
      label: 'Copy',
      keys: ['ctrl', 'c'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'ctrl_v',
      label: 'Paste',
      keys: ['ctrl', 'v'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'ctrl_z',
      label: 'Undo',
      keys: ['ctrl', 'z'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'ctrl_shift_esc',
      label: 'Task Manager',
      keys: ['ctrl', 'shift', 'esc'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'win_r',
      label: 'Run Dialog',
      keys: ['win', 'r'],
      isBuiltIn: true,
    ),
    KeyboardShortcut(
      id: 'prtsc',
      label: 'Screenshot Key',
      keys: ['printscreen'],
      isBuiltIn: true,
    ),
  ];
}
