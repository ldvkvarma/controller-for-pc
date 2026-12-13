import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/keyboard_input_controller.dart';
import '../models/keyboard_shortcut.dart';
import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';

enum _KeyboardViewMode { keys, shortcuts }

/// Full virtual PC keyboard, function keys, modifiers, shortcuts, and phone text sender.
class KeyboardScreen extends StatefulWidget {
  const KeyboardScreen({
    super.key,
    required this.onGoHome,
  });

  final VoidCallback onGoHome;

  @override
  State<KeyboardScreen> createState() => _KeyboardScreenState();
}

class _KeyboardScreenState extends State<KeyboardScreen> {
  static const List<String> _numberRow = [
    '1', '2', '3', '4', '5', '6', '7', '8', '9', '0',
  ];
  static const List<String> _row1 = ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'];
  static const List<String> _row2 = ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'];
  static const List<String> _row3 = ['z', 'x', 'c', 'v', 'b', 'n', 'm'];

  final TextEditingController _textController = TextEditingController();
  KeyboardInputController? _controller;
  _KeyboardViewMode _mode = _KeyboardViewMode.keys;
  bool _liveType = false;
  String _prevLiveText = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= KeyboardInputController(
      connection: context.read<ConnectionProvider>(),
      settings: context.read<SettingsProvider>(),
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _handleTextChanged(String value) {
    if (!_liveType) return;
    final ctrl = _controller!;
    final minLen =
        value.length < _prevLiveText.length ? value.length : _prevLiveText.length;
    var prefixLen = 0;
    while (prefixLen < minLen &&
        value.codeUnitAt(prefixLen) == _prevLiveText.codeUnitAt(prefixLen)) {
      prefixLen++;
    }

    final deletedCount = _prevLiveText.length - prefixLen;
    for (var i = 0; i < deletedCount; i++) {
      ctrl.tapKey('backspace');
    }
    if (value.length > prefixLen) {
      ctrl.sendText(value.substring(prefixLen));
    }
    _prevLiveText = value;
  }

  void _sendBatchText() {
    final text = _textController.text;
    if (text.isEmpty) return;
    _controller!.sendText(text);
    _textController.clear();
    _prevLiveText = '';
  }

  Future<void> _showAddShortcutDialog() async {
    final labelCtrl = TextEditingController();
    final selectedMods = <String>{'ctrl'};
    var selectedKey = 't';

    const availableKeys = [
      'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm',
      'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z',
      '0', '1', '2', '3', '4', '5', '6', '7', '8', '9',
      'f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f7', 'f8', 'f9', 'f10', 'f11', 'f12',
      'tab', 'enter', 'esc', 'space', 'delete',
    ];

    final created = await showDialog<KeyboardShortcut>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: AppTheme.surfaceCharcoal,
              title: const Text('New Custom Shortcut'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: labelCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Label',
                        hintText: 'Reopen Tab',
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Modifiers',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: ['ctrl', 'alt', 'shift', 'win'].map((mod) {
                        final active = selectedMods.contains(mod);
                        return FilterChip(
                          label: Text(mod.toUpperCase()),
                          selected: active,
                          onSelected: (val) {
                            setDialogState(() {
                              if (val) {
                                selectedMods.add(mod);
                              } else {
                                selectedMods.remove(mod);
                              }
                            });
                          },
                        );
                      }).toList(growable: false),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: selectedKey,
                      dropdownColor: AppTheme.surfaceElevated,
                      decoration: const InputDecoration(labelText: 'Key'),
                      items: availableKeys
                          .map(
                            (k) => DropdownMenuItem(
                              value: k,
                              child: Text(k.toUpperCase()),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedKey = val);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final label = labelCtrl.text.trim();
                    final keys = [
                      ...['ctrl', 'alt', 'shift', 'win'].where(selectedMods.contains),
                      selectedKey,
                    ];
                    Navigator.of(ctx).pop(
                      KeyboardShortcut(
                        id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                        label: label.isEmpty ? keys.join('+').toUpperCase() : label,
                        keys: keys,
                      ),
                    );
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    labelCtrl.dispose();
    if (created != null && mounted) {
      await context.read<SettingsProvider>().addCustomShortcut(created);
    }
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
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
          children: [
            if (!connected)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                            'Connect to your Windows PC to send keyboard input.',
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
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _textController,
                            enabled: connected,
                            autocorrect: false,
                            enableSuggestions: false,
                            onChanged: _handleTextChanged,
                            onSubmitted: (_) => _sendBatchText(),
                            decoration: InputDecoration(
                              hintText: _liveType
                                  ? 'Live typing to PC...'
                                  : 'Type text to send to PC...',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: connected && !_liveType ? _sendBatchText : null,
                          child: const Text('Send'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.bolt_rounded,
                          size: 16,
                          color: AppTheme.accentBlue,
                        ),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'Live Type (stream keystrokes immediately)',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Switch(
                          value: _liveType,
                          onChanged: connected
                              ? (val) {
                                  setState(() {
                                    _liveType = val;
                                    _prevLiveText = _textController.text;
                                  });
                                }
                              : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<_KeyboardViewMode>(
              segments: const [
                ButtonSegment(
                  value: _KeyboardViewMode.keys,
                  icon: Icon(Icons.keyboard_rounded, size: 18),
                  label: Text('Virtual Keys'),
                ),
                ButtonSegment(
                  value: _KeyboardViewMode.shortcuts,
                  icon: Icon(Icons.bolt_rounded, size: 18),
                  label: Text('Shortcuts'),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (sel) => setState(() => _mode = sel.first),
            ),
            const SizedBox(height: 12),
            if (_mode == _KeyboardViewMode.keys) ...[
              _buildModifierBar(controller, connected),
              const SizedBox(height: 8),
              _buildFunctionRow(controller, connected),
              const SizedBox(height: 8),
              _buildSpecialRow(controller, connected),
              const SizedBox(height: 10),
              _buildKeyRow(_numberRow, controller, connected),
              const SizedBox(height: 6),
              _buildKeyRow(_row1, controller, connected),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: _buildKeyRow(_row2, controller, connected),
              ),
              const SizedBox(height: 6),
              _buildBottomAlphaRow(controller, connected),
              const SizedBox(height: 6),
              _buildSpaceEnterRow(controller, connected),
              const SizedBox(height: 10),
              _buildArrowPad(controller, connected),
            ] else
              _buildShortcutsSection(controller, settings, connected),
          ],
        );
      },
    );
  }

  Widget _buildModifierBar(KeyboardInputController controller, bool connected) {
    const mods = [
      (id: 'ctrl', label: 'Ctrl'),
      (id: 'alt', label: 'Alt'),
      (id: 'shift', label: 'Shift'),
      (id: 'win', label: 'Win'),
    ];
    return Row(
      children: mods.map((m) {
        final active = controller.isModifierActive(m.id);
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _KeyCap(
              label: m.label,
              highlighted: active,
              enabled: connected,
              onPressed: () => controller.toggleModifier(m.id),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }

  Widget _buildFunctionRow(KeyboardInputController controller, bool connected) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 12,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, idx) {
          final key = 'f${idx + 1}';
          return SizedBox(
            width: 50,
            child: _KeyCap(
              label: key.toUpperCase(),
              enabled: connected,
              onPressed: () => controller.tapKey(key),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSpecialRow(KeyboardInputController controller, bool connected) {
    const specials = [
      (key: 'esc', label: 'Esc'),
      (key: 'tab', label: 'Tab'),
      (key: 'delete', label: 'Del'),
      (key: 'home', label: 'Home'),
      (key: 'end', label: 'End'),
    ];
    return Row(
      children: specials.map((s) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.5),
            child: _KeyCap(
              label: s.label,
              enabled: connected,
              onPressed: () => controller.tapKey(s.key),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }

  Widget _buildKeyRow(
    List<String> keys,
    KeyboardInputController controller,
    bool connected,
  ) {
    final shiftActive = controller.isModifierActive('shift');
    return Row(
      children: keys.map((k) {
        final label = shiftActive ? k.toUpperCase() : k;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _KeyCap(
              label: label,
              enabled: connected,
              onPressed: () => controller.tapKey(k),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }

  Widget _buildBottomAlphaRow(KeyboardInputController controller, bool connected) {
    final shiftActive = controller.isModifierActive('shift');
    return Row(
      children: [
        Expanded(
          flex: 14,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _KeyCap(
              label: 'Shift',
              highlighted: shiftActive,
              enabled: connected,
              onPressed: () => controller.toggleModifier('shift'),
            ),
          ),
        ),
        ..._row3.map((k) {
          return Expanded(
            flex: 10,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: _KeyCap(
                label: shiftActive ? k.toUpperCase() : k,
                enabled: connected,
                onPressed: () => controller.tapKey(k),
              ),
            ),
          );
        }),
        Expanded(
          flex: 14,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _KeyCap(
              label: 'Bksp',
              enabled: connected,
              onPressed: () => controller.tapKey('backspace'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSpaceEnterRow(KeyboardInputController controller, bool connected) {
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _KeyCap(
              label: ',',
              enabled: connected,
              onPressed: () => controller.tapKey(','),
            ),
          ),
        ),
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _KeyCap(
              label: 'Space',
              enabled: connected,
              onPressed: () => controller.tapKey('space'),
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _KeyCap(
              label: '.',
              enabled: connected,
              onPressed: () => controller.tapKey('.'),
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _KeyCap(
              label: 'Enter',
              highlighted: true,
              enabled: connected,
              onPressed: () => controller.tapKey('enter'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildArrowPad(KeyboardInputController controller, bool connected) {
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _KeyCap(
              label: '←',
              enabled: connected,
              onPressed: () => controller.tapKey('left'),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _KeyCap(
              label: '↑',
              enabled: connected,
              onPressed: () => controller.tapKey('up'),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _KeyCap(
              label: '↓',
              enabled: connected,
              onPressed: () => controller.tapKey('down'),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _KeyCap(
              label: '→',
              enabled: connected,
              onPressed: () => controller.tapKey('right'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShortcutsSection(
    KeyboardInputController controller,
    SettingsProvider settings,
    bool connected,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Windows & Productivity Shortcuts',
          style: TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.45,
          children: KeyboardShortcut.builtInWindowsShortcuts.map((shortcut) {
            return _ShortcutCard(
              shortcut: shortcut,
              enabled: connected,
              onTap: () => controller.sendHotkey(shortcut.keys),
            );
          }).toList(growable: false),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Custom Shortcuts',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextButton.icon(
              onPressed: _showAddShortcutDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Shortcut'),
            ),
          ],
        ),
        if (settings.customShortcuts.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Tap "Add Shortcut" to save custom key combos like Ctrl + Shift + T.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
              ),
            ),
          )
        else
          ...settings.customShortcuts.map(
            (shortcut) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  enabled: connected,
                  onTap: connected ? () => controller.sendHotkey(shortcut.keys) : null,
                  title: Text(
                    shortcut.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    shortcut.displayCombo,
                    style: const TextStyle(color: AppTheme.accentBlue, fontSize: 12),
                  ),
                  trailing: IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppTheme.statusError,
                    ),
                    onPressed: () => settings.deleteCustomShortcut(shortcut.id),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({
    required this.label,
    required this.enabled,
    required this.onPressed,
    this.highlighted = false,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Material(
        color: highlighted ? AppTheme.accentPurple : AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onPressed : null,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: highlighted ? AppTheme.accentPurple : AppTheme.borderSubtle,
              ),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: enabled ? AppTheme.textPrimary : AppTheme.textSecondary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard({
    required this.shortcut,
    required this.enabled,
    required this.onTap,
  });

  final KeyboardShortcut shortcut;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: enabled ? onTap : null,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                shortcut.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                shortcut.displayCombo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.accentBlue,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
