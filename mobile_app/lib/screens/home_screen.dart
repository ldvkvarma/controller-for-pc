import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/app_constants.dart';
import '../models/connection_status.dart';
import '../models/controller_profile.dart';
import '../models/pc_device.dart';
import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/pairing_sheet.dart';
import '../widgets/pc_connection_card.dart';
import '../widgets/quick_action_grid.dart';

/// Home dashboard displaying connection state, discovered/trusted PCs, quick actions & profiles.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onNavigateToTab,
  });

  final ValueChanged<int> onNavigateToTab;

  Future<void> _openManualPairing(BuildContext context, {DiscoveredPc? preset}) async {
    final settings = context.read<SettingsProvider>();
    final connection = context.read<ConnectionProvider>();

    final input = await PairingBottomSheet.show(
      context,
      initialIp: preset?.ipAddress ?? settings.lastManualIp,
      initialPort: preset?.wsPort ??
          (settings.lastManualPort > 0
              ? settings.lastManualPort
              : AppConstants.defaultWsPort),
      initialUseTls: preset?.useTls ?? true,
      lockTargetAddress: preset != null,
      pcTitle: preset?.hostname,
    );

    if (input == null || !context.mounted) return;
    await settings.saveManualTarget(input.ipAddress, input.port);

    final ok = await connection.pairWithPin(
      ipAddress: input.ipAddress,
      port: input.port,
      useTls: input.useTls,
      pin: input.pin,
      deviceName: 'Android Device',
      expectedFingerprint:
          preset != null && preset.certFingerprint.isNotEmpty
              ? preset.certFingerprint
              : null,
    );

    if (!context.mounted) return;
    if (!ok && connection.lastError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(connection.lastError!),
          backgroundColor: AppTheme.surfaceElevated,
        ),
      );
    }
  }

  void _selectProfile(BuildContext context, ControllerProfile profile) {
    final settings = context.read<SettingsProvider>();
    if (settings.hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
    settings.recordProfileUsed(profile.id);
    onNavigateToTab(profile.tabIndex);
  }

  @override
  Widget build(BuildContext context) {
    final connection = context.watch<ConnectionProvider>();
    final settings = context.watch<SettingsProvider>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        PcConnectionCard(
          phase: connection.phase,
          hostname: connection.activeHostname,
          ipAddress: connection.activeIp,
          wsPort: connection.activePort,
          quality: connection.quality,
          latencyMs: connection.latencyMs,
          telemetry: connection.telemetry,
          statusMessage: connection.statusMessage,
          onScanPressed: connection.scanLocalNetwork,
          onManualConnectPressed: () => _openManualPairing(context),
          onEmergencyDisconnectPressed: connection.emergencyDisconnect,
        ),
        if (connection.discoveredPcs.isNotEmpty) ...[
          const SizedBox(height: 20),
          const _SectionHeader(title: 'Discovered Windows PCs'),
          const SizedBox(height: 10),
          ...connection.discoveredPcs.map(
            (pc) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.devices_rounded,
                    color: AppTheme.accentBlue,
                  ),
                  title: Text(
                    pc.hostname,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${pc.ipAddress}:${pc.wsPort} • ${pc.useTls ? 'TLS' : 'WS'}',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                  trailing: FilledButton(
                    onPressed: () => _openManualPairing(context, preset: pc),
                    child: const Text('Pair'),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (connection.trustedPcs.isNotEmpty && !connection.isConnected) ...[
          const SizedBox(height: 20),
          const _SectionHeader(title: 'Saved Trusted PCs'),
          const SizedBox(height: 10),
          ...connection.trustedPcs.map(
            (pc) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.verified_user_rounded,
                    color: AppTheme.statusSuccess,
                  ),
                  title: Text(
                    pc.hostname,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${pc.ipAddress}:${pc.wsPort}',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                  trailing: OutlinedButton(
                    onPressed: connection.phase.isBusy
                        ? null
                        : () => connection.connectToTrustedPc(pc),
                    child: const Text('Connect'),
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 22),
        const _SectionHeader(title: 'Quick-Access Controls'),
        const SizedBox(height: 10),
        QuickAccessGrid(
          onSelectTab: (tabIndex) {
            if (settings.hapticsEnabled) {
              HapticFeedback.selectionClick();
            }
            onNavigateToTab(tabIndex);
          },
        ),
        const SizedBox(height: 22),
        const _SectionHeader(title: 'Recently Used Profiles'),
        const SizedBox(height: 10),
        RecentProfilesList(
          profileIds: settings.recentProfileIds,
          onSelectProfile: (profile) => _selectProfile(context, profile),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
    );
  }
}
