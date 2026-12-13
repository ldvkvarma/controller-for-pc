import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';

/// Coalesces high-frequency touch deltas into smooth 60Hz WebSocket mouse commands.
class MouseInputController extends ChangeNotifier {
  MouseInputController({
    required ConnectionProvider connection,
    required SettingsProvider settings,
  })  : _connection = connection,
        _settings = settings {
    _connection.addListener(_onConnectionChanged);
  }

  static const Duration _flushInterval = Duration(milliseconds: 16);

  final ConnectionProvider _connection;
  final SettingsProvider _settings;

  double _pendingDx = 0;
  double _pendingDy = 0;
  double _pendingScrollX = 0;
  double _pendingScrollY = 0;
  Timer? _flushTimer;
  bool _isDragging = false;

  bool get isDragging => _isDragging;

  void addMoveDelta(double rawDx, double rawDy) {
    if (!_connection.isConnected) return;
    final distance = math.sqrt((rawDx * rawDx) + (rawDy * rawDy));
    final speedBoost =
        1.0 + ((_settings.cursorSpeed - 0.5) * math.min(distance, 24.0) / 18.0);
    final gain = _settings.mouseSensitivity * math.max(0.5, speedBoost);

    _pendingDx += rawDx * gain;
    _pendingDy += rawDy * gain;
    _ensureFlushTimer();
  }

  void addScrollDelta(double rawDx, double rawDy) {
    if (!_connection.isConnected) return;
    // Scale pixel scroll deltas down to discrete PyAutoGUI scroll clicks
    final factor = _settings.scrollSensitivity * 0.14;
    _pendingScrollX += rawDx * factor;
    _pendingScrollY += rawDy * factor;
    _ensureFlushTimer();
  }

  Future<void> leftClick() => _sendClick('left', 1);

  Future<void> rightClick() => _sendClick('right', 1);

  Future<void> doubleClick() => _sendClick('left', 2);

  Future<void> toggleDragLock() async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) {
      HapticFeedback.mediumImpact();
    }
    if (_isDragging) {
      _isDragging = false;
      notifyListeners();
      await _safeSend('up', {'button': 'left'});
    } else {
      _isDragging = true;
      notifyListeners();
      await _safeSend('down', {'button': 'left'});
    }
  }

  Future<void> releaseDragIfActive() async {
    if (!_isDragging) return;
    _isDragging = false;
    notifyListeners();
    if (_connection.isConnected) {
      await _safeSend('up', {'button': 'left'});
    }
  }

  Future<void> _sendClick(String button, int count) async {
    if (!_connection.isConnected) return;
    if (_settings.hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
    if (_isDragging && button == 'left') {
      _isDragging = false;
      notifyListeners();
      await _safeSend('up', {'button': 'left'});
      return;
    }
    await _safeSend('click', {'button': button, 'count': count});
  }

  void _ensureFlushTimer() {
    if (_flushTimer?.isActive == true) return;
    _flushTimer = Timer(_flushInterval, _flushPendingDeltas);
  }

  void _flushPendingDeltas() {
    _flushTimer = null;
    if (!_connection.isConnected) {
      _pendingDx = 0;
      _pendingDy = 0;
      _pendingScrollX = 0;
      _pendingScrollY = 0;
      return;
    }

    if (_pendingDx.abs() >= 0.15 || _pendingDy.abs() >= 0.15) {
      final dx = double.parse(_pendingDx.toStringAsFixed(2));
      final dy = double.parse(_pendingDy.toStringAsFixed(2));
      _pendingDx = 0;
      _pendingDy = 0;
      unawaited(_safeSend('move', {'dx': dx, 'dy': dy}));
    }

    if (_pendingScrollX.abs() >= 0.3 || _pendingScrollY.abs() >= 0.3) {
      final sx = double.parse(_pendingScrollX.toStringAsFixed(2));
      final sy = double.parse(_pendingScrollY.toStringAsFixed(2));
      _pendingScrollX = 0;
      _pendingScrollY = 0;
      unawaited(_safeSend('scroll', {'dx': sx, 'dy': sy}));
    }
  }

  Future<void> _safeSend(String action, Map<String, dynamic> payload) async {
    try {
      await _connection.sendCommand(
        type: 'mouse',
        action: action,
        payload: payload,
      );
    } catch (_) {
      // ConnectionProvider tracks disconnect state cleanly
    }
  }

  void _onConnectionChanged() {
    if (!_connection.isConnected && _isDragging) {
      _isDragging = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _connection.removeListener(_onConnectionChanged);
    _flushTimer?.cancel();
    super.dispose();
  }
}
