import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/gaming_profile.dart';
import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';

/// Coordinates analog sticks, triggers, buttons, and profile syncing for Gaming mode.
class GamingInputController extends ChangeNotifier {
  GamingInputController({
    required ConnectionProvider connection,
    required SettingsProvider settings,
  })  : _connection = connection,
        _settings = settings {
    _connection.addListener(_onConnectionChanged);
    if (_connection.isConnected) {
      _wasConnected = true;
      _lastXinputAvailable = _connection.telemetry?.xinputAvailable ?? false;
      unawaited(syncProfile(_settings.activeGamingProfile, force: true));
    }
  }

  static const Duration _stateInterval = Duration(milliseconds: 16);

  final ConnectionProvider _connection;
  final SettingsProvider _settings;

  double _lx = 0;
  double _ly = 0;
  double _rx = 0;
  double _ry = 0;
  double _lt = 0;
  double _rt = 0;
  final Set<String> _pressedButtons = <String>{};
  Timer? _stateTimer;
  bool _dirtyState = false;
  bool _wasConnected = false;
  bool _lastXinputAvailable = false;
  String? _lastConfiguredProfileKey;

  Set<String> get pressedButtons => Set.unmodifiable(_pressedButtons);
  bool isPressed(String button) => _pressedButtons.contains(button);

  Future<void> syncProfile(GamingProfile profile, {bool force = false}) async {
    if (!_connection.isConnected) return;
    final key =
        '${profile.id}:${profile.mode.wireName}:${profile.deadzone}:${profile.buttonMap}';
    if (!force && key == _lastConfiguredProfileKey) return;
    _lastConfiguredProfileKey = key;

    final effectiveMode = (profile.mode == GamepadMode.xinput &&
            _connection.telemetry?.xinputAvailable != true)
        ? 'wasd'
        : profile.mode.wireName;

    await _safeSend('config', {
      'mode': effectiveMode,
      'deadzone': profile.deadzone,
      'button_map': profile.buttonMap,
    });
  }

  void setLeftStick(double rawX, double rawY, GamingProfile profile) {
    final sens = profile.sensitivity * _settings.joystickSensitivity;
    _lx = (rawX * sens).clamp(-1.0, 1.0);
    _ly = (rawY * sens).clamp(-1.0, 1.0);
    _scheduleOrFlushZero(isZero: _lx == 0 && _ly == 0);
  }

  void setRightStick(double rawX, double rawY, GamingProfile profile) {
    final sens = profile.sensitivity * _settings.joystickSensitivity;
    _rx = (rawX * sens).clamp(-1.0, 1.0);
    _ry = (rawY * sens).clamp(-1.0, 1.0);
    _scheduleOrFlushZero(isZero: _rx == 0 && _ry == 0);
  }

  Future<void> setButton(String button, bool pressed) async {
    if (!_connection.isConnected) return;
    if (pressed && !_pressedButtons.contains(button)) {
      _pressedButtons.add(button);
      if (_settings.hapticsEnabled) {
        HapticFeedback.lightImpact();
      }
      notifyListeners();
      await _safeSend('button', {'button': button, 'pressed': true});
    } else if (!pressed && _pressedButtons.contains(button)) {
      _pressedButtons.remove(button);
      notifyListeners();
      await _safeSend('button', {'button': button, 'pressed': false});
    }

    if (button == 'lt' || button == 'rt') {
      _lt = _pressedButtons.contains('lt') ? 1.0 : 0.0;
      _rt = _pressedButtons.contains('rt') ? 1.0 : 0.0;
      _flushState();
    }
  }

  Future<void> releaseAll() async {
    _lx = 0;
    _ly = 0;
    _rx = 0;
    _ry = 0;
    _lt = 0;
    _rt = 0;
    _pressedButtons.clear();
    _stateTimer?.cancel();
    _stateTimer = null;
    notifyListeners();
    if (_connection.isConnected) {
      await _safeSend('release_all', const {});
    }
  }

  void _scheduleOrFlushZero({required bool isZero}) {
    _dirtyState = true;
    if (isZero) {
      _flushState();
      return;
    }
    if (_stateTimer?.isActive != true) {
      _stateTimer = Timer(_stateInterval, _flushState);
    }
  }

  void _flushState() {
    _stateTimer?.cancel();
    _stateTimer = null;
    if (!_dirtyState || !_connection.isConnected) return;
    _dirtyState = false;
    unawaited(
      _safeSend('state', {
        'lx': double.parse(_lx.toStringAsFixed(3)),
        'ly': double.parse(_ly.toStringAsFixed(3)),
        'rx': double.parse(_rx.toStringAsFixed(3)),
        'ry': double.parse(_ry.toStringAsFixed(3)),
        'lt': _lt,
        'rt': _rt,
      }),
    );
  }

  Future<void> _safeSend(String action, Map<String, dynamic> payload) async {
    try {
      await _connection.sendCommand(
        type: 'gamepad',
        action: action,
        payload: payload,
      );
    } catch (_) {}
  }

  void _onConnectionChanged() {
    final connected = _connection.isConnected;
    final xinputNow = _connection.telemetry?.xinputAvailable ?? false;

    if (connected && !_wasConnected) {
      _wasConnected = true;
      _lastXinputAvailable = xinputNow;
      _lastConfiguredProfileKey = null;
      unawaited(syncProfile(_settings.activeGamingProfile, force: true));
    } else if (connected && xinputNow != _lastXinputAvailable) {
      _lastXinputAvailable = xinputNow;
      _lastConfiguredProfileKey = null;
      unawaited(syncProfile(_settings.activeGamingProfile, force: true));
    } else if (!connected && _wasConnected) {
      _wasConnected = false;
      _lastXinputAvailable = false;
      _lastConfiguredProfileKey = null;
      _lx = 0;
      _ly = 0;
      _rx = 0;
      _ry = 0;
      _lt = 0;
      _rt = 0;
      _pressedButtons.clear();
      _stateTimer?.cancel();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _connection.removeListener(_onConnectionChanged);
    _stateTimer?.cancel();
    super.dispose();
  }
}
