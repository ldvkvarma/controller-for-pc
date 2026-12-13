import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';

/// Settings screen for trusted PCs, input sensitivity defaults, and security options.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final connection = context.watch<ConnectionProvider>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const _SettingsSectionTitle('Trusted Windows PCs'),
        const SizedBox(height: 10),
        if (connection.trustedPcs.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No trusted PCs paired yet. Pair from the Home tab using the 6-digit PIN from your Windows server.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              ),
            ),
          )
        else
          ...connection.trustedPcs.map(
            (pc) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.shield_rounded,
                    color: AppTheme.accentPurple,
                  ),
                  title: Text(
                    pc.hostname,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${pc.ipAddress}:${pc.wsPort} • ${pc.useTls ? 'TLS Pinned' : 'Plain WS'}',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                  trailing: IconButton(
                    tooltip: 'Forget PC',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppTheme.statusError,
                    ),
                    onPressed: () => connection.forgetTrustedPc(pc.deviceId),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        const _SettingsSectionTitle('Controller Sensitivity'),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Mouse Sensitivity',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${settings.mouseSensitivity.toStringAsFixed(1)}x',
                      style: const TextStyle(
                        color: AppTheme.accentPurple,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.mouseSensitivity,
                  min: 0.3,
                  max: 5.0,
                  divisions: 47,
                  onChanged: settings.setMouseSensitivity,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Cursor Speed (Acceleration)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${settings.cursorSpeed.toStringAsFixed(1)}x',
                      style: const TextStyle(
                        color: AppTheme.accentPurple,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.cursorSpeed,
                  min: 0.5,
                  max: 2.5,
                  divisions: 20,
                  onChanged: settings.setCursorSpeed,
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Joystick Sensitivity',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${settings.joystickSensitivity.toStringAsFixed(1)}x',
                      style: const TextStyle(
                        color: AppTheme.accentBlue,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: settings.joystickSensitivity,
                  min: 0.3,
                  max: 3.0,
                  divisions: 27,
                  onChanged: settings.setJoystickSensitivity,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const _SettingsSectionTitle('Connection & Feedback'),
        const SizedBox(height: 10),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Auto-Reconnect on Drop'),
                subtitle: const Text(
                  'Automatically retry trusted PC after temporary Wi-Fi hiccups',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                value: settings.autoReconnect,
                onChanged: settings.setAutoReconnect,
              ),
              const Divider(height: 1, color: AppTheme.borderSubtle),
              SwitchListTile(
                title: const Text('Haptic Feedback'),
                subtitle: const Text(
                  'Tactile vibration for clicks, buttons, and D-pad',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                value: settings.hapticsEnabled,
                onChanged: settings.setHapticsEnabled,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _SettingsSectionTitle('Security & Network'),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SecurityRow(
                  icon: Icons.lan_rounded,
                  text: 'Local LAN only (Router Wi-Fi <-> Ethernet)',
                ),
                const SizedBox(height: 10),
                const _SecurityRow(
                  icon: Icons.enhanced_encryption_rounded,
                  text: 'TLS wss:// encryption with certificate fingerprint pinning',
                ),
                const SizedBox(height: 10),
                const _SecurityRow(
                  icon: Icons.health_and_safety_rounded,
                  text: 'Automatic emergency release of held keys on disconnect or app pause',
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: connection.isConnected
                            ? connection.releaseHeldInputs
                            : null,
                        icon: const Icon(Icons.pan_tool_rounded, size: 17),
                        label: const Text('Release Inputs'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: connection.trustedPcs.isEmpty
                            ? null
                            : () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: AppTheme.surfaceCharcoal,
                                    title: const Text('Forget All Paired PCs?'),
                                    content: const Text(
                                      'This clears all saved pairing tokens from Android Keystore.',
                                      style: TextStyle(color: AppTheme.textSecondary),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppTheme.statusError,
                                        ),
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: const Text('Forget All'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await connection.forgetAllTrustedPcs();
                                }
                              },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.statusError,
                        ),
                        icon: const Icon(Icons.delete_sweep_rounded, size: 17),
                        label: const Text('Clear Trust'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsSectionTitle extends StatelessWidget {
  const _SettingsSectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
    );
  }
}

class _SecurityRow extends StatelessWidget {
  const _SecurityRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppTheme.accentBlue),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
          ),
        ),
      ],
    );
  }
}
