import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';

/// Coordinates virtual key taps, sticky modifiers, shortcuts, and phone-to-PC text input.
class KeyboardInputController extends ChangeNotifier {
  KeyboardInputController({
    required ConnectionProvider connection,
    required SettingsProvider settings,
  })  : _connection = connection,
        _settings = settings {
    _connection.addListener(_onConnectionChanged);
  }

  final ConnectionProvider _connection;
  final SettingsProvider _settings;
  final Set<String> _activeModifiers = <String>{};

  Set<String> get activeModifiers => Set.unmodifiable(_activeModifiers);
  bool isModifierActive(String mod) => _activeModifiers.contains(mod);

  void toggleModifier(String mod) {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
    if (_activeModifiers.contains(mod)) {
      _activeModifiers.remove(mod);
    } else {
      _activeModifiers.add(mod);
    }
    notifyListeners();
  }

  void clearModifiers() {
    if (_activeModifiers.isEmpty) return;
    _activeModifiers.clear();
    notifyListeners();
  }

  Future<void> tapKey(String key) async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
    final mods = _activeModifiers.toList(growable: false);
    if (_activeModifiers.isNotEmpty) {
      _activeModifiers.clear();
      notifyListeners();
    }
    await _safeSend('tap', {
      'key': key,
      if (mods.isNotEmpty) 'modifiers': mods,
    });
  }

  Future<void> sendHotkey(List<String> keys) async {
    if (!_connection.isConnected || keys.isEmpty) return;
    if (_settings.hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
    await _safeSend('hotkey', {'keys': keys});
  }

  Future<void> sendText(String text) async {
    if (!_connection.isConnected || text.isEmpty) return;
    if (_settings.hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
    // Chunk large strings safely under server MAX_TEXT_LENGTH (1000)
    const chunkSize = 500;
    for (var offset = 0; offset < text.length; offset += chunkSize) {
      final end = (offset + chunkSize < text.length) ? offset + chunkSize : text.length;
      await _safeSend('text', {'text': text.substring(offset, end)});
    }
  }

  Future<void> _safeSend(String action, Map<String, dynamic> payload) async {
    try {
      await _connection.sendCommand(
        type: 'keyboard',
        action: action,
        payload: payload,
      );
    } catch (_) {}
  }

  void _onConnectionChanged() {
    if (!_connection.isConnected && _activeModifiers.isNotEmpty) {
      _activeModifiers.clear();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _connection.removeListener(_onConnectionChanged);
    super.dispose();
  }
}
