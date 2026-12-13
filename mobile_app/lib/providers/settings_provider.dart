import 'package:flutter/foundation.dart';

import '../models/gaming_profile.dart';
import '../models/keyboard_shortcut.dart';
import '../services/storage_service.dart';

/// Manages persisted user preferences (sensitivity, haptics, auto-reconnect, profiles).
class SettingsProvider extends ChangeNotifier {
  SettingsProvider({required AppStorage storage}) : _storage = storage;

  final AppStorage _storage;
  AppPreferencesData _data = const AppPreferencesData();
  bool _loaded = false;

  AppPreferencesData get data => _data;
  bool get isLoaded => _loaded;
  double get mouseSensitivity => _data.mouseSensitivity;
  double get cursorSpeed => _data.cursorSpeed;
  double get scrollSensitivity => _data.scrollSensitivity;
  double get joystickSensitivity => _data.joystickSensitivity;
  bool get hapticsEnabled => _data.hapticsEnabled;
  bool get autoReconnect => _data.autoReconnect;
  String get lastManualIp => _data.lastManualIp;
  int get lastManualPort => _data.lastManualPort;
  List<String> get recentProfileIds => _data.recentProfileIds;
  List<KeyboardShortcut> get customShortcuts => _data.customShortcuts;
  List<GamingProfile> get gamingProfiles => _data.gamingProfiles;
  String get activeGamingProfileId => _data.activeGamingProfileId;

  GamingProfile get activeGamingProfile => _data.gamingProfiles.firstWhere(
        (p) => p.id == _data.activeGamingProfileId,
        orElse: () => _data.gamingProfiles.first,
      );

  Future<void> load() async {
    _data = await _storage.loadPreferences();
    _loaded = true;
    notifyListeners();
  }

  Future<void> setMouseSensitivity(double value) async {
    final clamped = double.parse(value.clamp(0.3, 5.0).toStringAsFixed(2));
    _data = _data.copyWith(mouseSensitivity: clamped);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> setCursorSpeed(double value) async {
    final clamped = double.parse(value.clamp(0.5, 2.5).toStringAsFixed(2));
    _data = _data.copyWith(cursorSpeed: clamped);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> setScrollSensitivity(double value) async {
    final clamped = double.parse(value.clamp(0.4, 3.0).toStringAsFixed(2));
    _data = _data.copyWith(scrollSensitivity: clamped);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> setJoystickSensitivity(double value) async {
    final clamped = double.parse(value.clamp(0.3, 3.0).toStringAsFixed(2));
    _data = _data.copyWith(joystickSensitivity: clamped);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    _data = _data.copyWith(hapticsEnabled: enabled);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> setAutoReconnect(bool enabled) async {
    _data = _data.copyWith(autoReconnect: enabled);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> saveManualTarget(String ip, int port) async {
    _data = _data.copyWith(lastManualIp: ip.trim(), lastManualPort: port);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> recordProfileUsed(String profileId) async {
    final updated = [
      profileId,
      ..._data.recentProfileIds.where((id) => id != profileId),
    ].take(4).toList(growable: false);
    _data = _data.copyWith(recentProfileIds: updated);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> addCustomShortcut(KeyboardShortcut shortcut) async {
    final updated = [..._data.customShortcuts, shortcut];
    _data = _data.copyWith(customShortcuts: updated);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> deleteCustomShortcut(String id) async {
    final updated = _data.customShortcuts
        .where((s) => s.id != id)
        .toList(growable: false);
    _data = _data.copyWith(customShortcuts: updated);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> selectGamingProfile(String profileId) async {
    _data = _data.copyWith(activeGamingProfileId: profileId);
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> upsertGamingProfile(GamingProfile profile) async {
    final exists = _data.gamingProfiles.any((p) => p.id == profile.id);
    final updated = exists
        ? _data.gamingProfiles
            .map((p) => p.id == profile.id ? profile : p)
            .toList(growable: false)
        : [..._data.gamingProfiles, profile];
    _data = _data.copyWith(
      gamingProfiles: updated,
      activeGamingProfileId: profile.id,
    );
    notifyListeners();
    await _storage.savePreferences(_data);
  }

  Future<void> deleteGamingProfile(String id) async {
    if (_data.gamingProfiles.length <= 1) return;
    final updated = _data.gamingProfiles
        .where((p) => p.id != id)
        .toList(growable: false);
    final nextActive = _data.activeGamingProfileId == id
        ? updated.first.id
        : _data.activeGamingProfileId;
    _data = _data.copyWith(
      gamingProfiles: updated,
      activeGamingProfileId: nextActive,
    );
    notifyListeners();
    await _storage.savePreferences(_data);
  }
}
