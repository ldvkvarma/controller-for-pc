import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/gaming_profile.dart';
import '../models/keyboard_shortcut.dart';
import '../models/pc_device.dart';

/// Sensitive pairing credentials persisted in Android Keystore.
class TrustedCredentials {
  const TrustedCredentials({
    required this.deviceId,
    required this.deviceToken,
    required this.certFingerprint,
  });

  final String deviceId;
  final String deviceToken;
  final String certFingerprint;
}

/// Non-sensitive user preferences persisted across launches.
class AppPreferencesData {
  const AppPreferencesData({
    this.mouseSensitivity = 1.5,
    this.cursorSpeed = 1.2,
    this.scrollSensitivity = 1.0,
    this.joystickSensitivity = 1.0,
    this.hapticsEnabled = true,
    this.autoReconnect = true,
    this.lastManualIp = '',
    this.lastManualPort = 8765,
    this.recentProfileIds = const [
      'precision_mouse',
      'xbox_xinput',
      'wasd_fps',
      'couch_media',
    ],
    this.customShortcuts = const [],
    this.gamingProfiles = GamingProfile.builtInProfiles,
    this.activeGamingProfileId = 'fps_wasd',
  });

  final double mouseSensitivity;
  final double cursorSpeed;
  final double scrollSensitivity;
  final double joystickSensitivity;
  final bool hapticsEnabled;
  final bool autoReconnect;
  final String lastManualIp;
  final int lastManualPort;
  final List<String> recentProfileIds;
  final List<KeyboardShortcut> customShortcuts;
  final List<GamingProfile> gamingProfiles;
  final String activeGamingProfileId;

  AppPreferencesData copyWith({
    double? mouseSensitivity,
    double? cursorSpeed,
    double? scrollSensitivity,
    double? joystickSensitivity,
    bool? hapticsEnabled,
    bool? autoReconnect,
    String? lastManualIp,
    int? lastManualPort,
    List<String>? recentProfileIds,
    List<KeyboardShortcut>? customShortcuts,
    List<GamingProfile>? gamingProfiles,
    String? activeGamingProfileId,
  }) {
    return AppPreferencesData(
      mouseSensitivity: mouseSensitivity ?? this.mouseSensitivity,
      cursorSpeed: cursorSpeed ?? this.cursorSpeed,
      scrollSensitivity: scrollSensitivity ?? this.scrollSensitivity,
      joystickSensitivity: joystickSensitivity ?? this.joystickSensitivity,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      autoReconnect: autoReconnect ?? this.autoReconnect,
      lastManualIp: lastManualIp ?? this.lastManualIp,
      lastManualPort: lastManualPort ?? this.lastManualPort,
      recentProfileIds: recentProfileIds ?? this.recentProfileIds,
      customShortcuts: customShortcuts ?? this.customShortcuts,
      gamingProfiles: gamingProfiles ?? this.gamingProfiles,
      activeGamingProfileId:
          activeGamingProfileId ?? this.activeGamingProfileId,
    );
  }
}

/// Abstract persistence boundary (implemented by platform storage and test memory).
abstract class AppStorage {
  Future<AppPreferencesData> loadPreferences();
  Future<void> savePreferences(AppPreferencesData prefs);

  Future<List<TrustedPcRecord>> loadTrustedPcs();
  Future<void> saveTrustedPcs(List<TrustedPcRecord> pcs);

  Future<TrustedCredentials?> loadCredentials(String deviceId);
  Future<void> saveCredentials(TrustedCredentials credentials);
  Future<void> deleteCredentials(String deviceId);
}

/// Production storage backed by SharedPreferences and FlutterSecureStorage.
class PlatformAppStorage implements AppStorage {
  PlatformAppStorage({
    FlutterSecureStorage? secureStorage,
  }) : _secure = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  static const String _keyMouseSens = 'pref_mouse_sens';
  static const String _keyCursorSpeed = 'pref_cursor_speed';
  static const String _keyScrollSens = 'pref_scroll_sens';
  static const String _keyJoySens = 'pref_joy_sens';
  static const String _keyHaptics = 'pref_haptics';
  static const String _keyAutoReconnect = 'pref_auto_reconnect';
  static const String _keyLastIp = 'pref_last_ip';
  static const String _keyLastPort = 'pref_last_port';
  static const String _keyRecentProfiles = 'pref_recent_profiles';
  static const String _keyCustomShortcuts = 'pref_custom_shortcuts_v1';
  static const String _keyGamingProfiles = 'pref_gaming_profiles_v1';
  static const String _keyActiveGamingProfile = 'pref_active_gaming_profile';
  static const String _keyTrustedPcs = 'trusted_pcs_v1';

  final FlutterSecureStorage _secure;

  String _tokenKey(String deviceId) => 'pcrc_token_$deviceId';
  String _fpKey(String deviceId) => 'pcrc_fp_$deviceId';

  @override
  Future<AppPreferencesData> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    return AppPreferencesData(
      mouseSensitivity: prefs.getDouble(_keyMouseSens) ?? 1.5,
      cursorSpeed: prefs.getDouble(_keyCursorSpeed) ?? 1.2,
      scrollSensitivity: prefs.getDouble(_keyScrollSens) ?? 1.0,
      joystickSensitivity: prefs.getDouble(_keyJoySens) ?? 1.0,
      hapticsEnabled: prefs.getBool(_keyHaptics) ?? true,
      autoReconnect: prefs.getBool(_keyAutoReconnect) ?? true,
      lastManualIp: prefs.getString(_keyLastIp) ?? '',
      lastManualPort: prefs.getInt(_keyLastPort) ?? 8765,
      recentProfileIds: prefs.getStringList(_keyRecentProfiles) ??
          const ['precision_mouse', 'xbox_xinput', 'wasd_fps', 'couch_media'],
      customShortcuts: _decodeShortcuts(prefs.getString(_keyCustomShortcuts)),
      gamingProfiles: _decodeGamingProfiles(prefs.getString(_keyGamingProfiles)),
      activeGamingProfileId:
          prefs.getString(_keyActiveGamingProfile) ?? 'fps_wasd',
    );
  }

  List<GamingProfile> _decodeGamingProfiles(String? raw) {
    if (raw == null || raw.isEmpty) return GamingProfile.builtInProfiles;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final parsed = list
          .whereType<Map<String, dynamic>>()
          .map(GamingProfile.fromJson)
          .where((p) => p.id.isNotEmpty)
          .toList(growable: false);
      return parsed.isNotEmpty ? parsed : GamingProfile.builtInProfiles;
    } catch (_) {
      return GamingProfile.builtInProfiles;
    }
  }

  List<KeyboardShortcut> _decodeShortcuts(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(KeyboardShortcut.fromJson)
          .where((s) => s.id.isNotEmpty && s.keys.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> savePreferences(AppPreferencesData data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyMouseSens, data.mouseSensitivity);
    await prefs.setDouble(_keyCursorSpeed, data.cursorSpeed);
    await prefs.setDouble(_keyScrollSens, data.scrollSensitivity);
    await prefs.setDouble(_keyJoySens, data.joystickSensitivity);
    await prefs.setBool(_keyHaptics, data.hapticsEnabled);
    await prefs.setBool(_keyAutoReconnect, data.autoReconnect);
    await prefs.setString(_keyLastIp, data.lastManualIp);
    await prefs.setInt(_keyLastPort, data.lastManualPort);
    await prefs.setStringList(_keyRecentProfiles, data.recentProfileIds);
    await prefs.setString(
      _keyCustomShortcuts,
      jsonEncode(data.customShortcuts.map((e) => e.toJson()).toList(growable: false)),
    );
    await prefs.setString(
      _keyGamingProfiles,
      jsonEncode(data.gamingProfiles.map((e) => e.toJson()).toList(growable: false)),
    );
    await prefs.setString(_keyActiveGamingProfile, data.activeGamingProfileId);
  }

  @override
  Future<List<TrustedPcRecord>> loadTrustedPcs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyTrustedPcs);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(TrustedPcRecord.fromJson)
          .where((pc) => pc.deviceId.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> saveTrustedPcs(List<TrustedPcRecord> pcs) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(pcs.map((e) => e.toJson()).toList(growable: false));
    await prefs.setString(_keyTrustedPcs, encoded);
  }

  @override
  Future<TrustedCredentials?> loadCredentials(String deviceId) async {
    final token = await _secure.read(key: _tokenKey(deviceId));
    if (token == null || token.isEmpty) return null;
    final fp = await _secure.read(key: _fpKey(deviceId)) ?? '';
    return TrustedCredentials(
      deviceId: deviceId,
      deviceToken: token,
      certFingerprint: fp,
    );
  }

  @override
  Future<void> saveCredentials(TrustedCredentials credentials) async {
    await _secure.write(
      key: _tokenKey(credentials.deviceId),
      value: credentials.deviceToken,
    );
    await _secure.write(
      key: _fpKey(credentials.deviceId),
      value: credentials.certFingerprint,
    );
  }

  @override
  Future<void> deleteCredentials(String deviceId) async {
    await _secure.delete(key: _tokenKey(deviceId));
    await _secure.delete(key: _fpKey(deviceId));
  }
}
