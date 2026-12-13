import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';

/// Represents an open top-level window on the Windows PC.
class PcWindowEntry {
  const PcWindowEntry({required this.hwnd, required this.title});

  final int hwnd;
  final String title;
}

/// Represents a PC-allowlisted custom command entry.
class PcCustomCommand {
  const PcCustomCommand({required this.id, required this.label});

  final String id;
  final String label;
}

/// Dispatches Media playback and confirmation-gated Windows PC control commands.
class MediaSystemController extends ChangeNotifier {
  MediaSystemController({
    required ConnectionProvider connection,
    required SettingsProvider settings,
  })  : _connection = connection,
        _settings = settings;

  final ConnectionProvider _connection;
  final SettingsProvider _settings;

  List<PcWindowEntry> _openWindows = const [];
  List<PcCustomCommand> _customCommands = const [];
  bool _loadingWindows = false;
  String? _lastFeedback;

  List<PcWindowEntry> get openWindows => _openWindows;
  List<PcCustomCommand> get customCommands => _customCommands;
  bool get loadingWindows => _loadingWindows;
  String? get lastFeedback => _lastFeedback;

  Future<void> sendMediaAction(
    String action, {
    Map<String, dynamic> payload = const {},
  }) async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
    try {
      await _connection.sendCommand(
        type: 'media',
        action: action,
        payload: payload,
      );
    } catch (_) {}
  }

  Future<String?> takeScreenshot() async {
    if (!_connection.isConnected) return null;
    if (_settings.hapticsEnabled) HapticFeedback.mediumImpact();
    final data = await _safeRequest('screenshot');
    final filename = data?['filename'] as String?;
    _lastFeedback = filename != null
        ? 'Screenshot saved on PC: $filename'
        : 'Screenshot captured on PC.';
    notifyListeners();
    return _lastFeedback;
  }

  Future<void> openApp(String appId) async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) HapticFeedback.selectionClick();
    await _safeRequest('open_app', payload: {'app_id': appId});
    _lastFeedback = 'Launched $appId on PC.';
    notifyListeners();
  }

  Future<void> switchWindowNext() async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) HapticFeedback.selectionClick();
    await _connection.sendCommand(type: 'system', action: 'switch_window_next');
  }

  Future<void> refreshOpenWindows() async {
    if (!_connection.isConnected) return;
    _loadingWindows = true;
    notifyListeners();
    try {
      final data = await _safeRequest('list_windows');
      final raw = data?['windows'] as List<dynamic>? ?? const [];
      _openWindows = raw
          .whereType<Map<String, dynamic>>()
          .map(
            (w) => PcWindowEntry(
              hwnd: (w['hwnd'] as num?)?.toInt() ?? 0,
              title: w['title'] as String? ?? 'Window',
            ),
          )
          .where((w) => w.hwnd > 0)
          .toList(growable: false);
    } finally {
      _loadingWindows = false;
      notifyListeners();
    }
  }

  Future<void> focusWindow(int hwnd) async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) HapticFeedback.selectionClick();
    await _safeRequest('focus_window', payload: {'hwnd': hwnd});
  }

  Future<void> refreshCustomCommands() async {
    if (!_connection.isConnected) return;
    final data = await _safeRequest('list_custom_commands');
    final raw = data?['commands'] as List<dynamic>? ?? const [];
    _customCommands = raw
        .whereType<Map<String, dynamic>>()
        .map(
          (c) => PcCustomCommand(
            id: c['id'] as String? ?? '',
            label: c['label'] as String? ?? 'Custom Command',
          ),
        )
        .where((c) => c.id.isNotEmpty)
        .toList(growable: false);
    notifyListeners();
  }

  Future<void> runConfirmedCustomCommand(PcCustomCommand cmd) async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) HapticFeedback.mediumImpact();
    await _safeRequest(
      'run_custom_command',
      payload: {'command_id': cmd.id, 'confirmed': true},
    );
    _lastFeedback = 'Executed: ${cmd.label}';
    notifyListeners();
  }

  Future<void> executeConfirmedPowerAction(String action) async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) HapticFeedback.heavyImpact();
    await _safeRequest(action, payload: {'confirmed': true});
    _lastFeedback = 'Executed PC action: $action';
    notifyListeners();
  }

  Future<Map<String, dynamic>?> _safeRequest(
    String action, {
    Map<String, dynamic> payload = const {},
  }) async {
    try {
      return await _connection.sendRequest(
        type: 'system',
        action: action,
        payload: payload,
      );
    } catch (err) {
      _lastFeedback = err.toString();
      notifyListeners();
      return null;
    }
  }
}
