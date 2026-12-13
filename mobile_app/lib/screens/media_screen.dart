import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/media_system_controller.dart';
import '../providers/connection_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';

enum _MediaTabSection { media, pcControls }

/// Media playback remote and confirmation-gated Windows 11 PC controls.
class MediaScreen extends StatefulWidget {
  const MediaScreen({
    super.key,
    required this.onGoHome,
  });

  final VoidCallback onGoHome;

  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  MediaSystemController? _controller;
  _MediaTabSection _section = _MediaTabSection.media;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= MediaSystemController(
      connection: context.read<ConnectionProvider>(),
      settings: context.read<SettingsProvider>(),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _confirmAndRun({
    required String title,
    required String message,
    required String confirmLabel,
    required Future<void> Function() onConfirm,
    bool isDestructive = false,
  }) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceCharcoal,
        title: Text(title),
        content: Text(
          message,
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: isDestructive
                ? FilledButton.styleFrom(backgroundColor: AppTheme.statusError)
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (approved == true) {
      await onConfirm();
    }
  }

  @override
  Widget build(BuildContext context) {
    final connection = context.watch<ConnectionProvider>();
    final controller = _controller!;
    final connected = connection.isConnected;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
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
                            'Connect to your Windows PC to use media & PC controls.',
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
            SegmentedButton<_MediaTabSection>(
              segments: const [
                ButtonSegment(
                  value: _MediaTabSection.media,
                  icon: Icon(Icons.music_note_rounded, size: 18),
                  label: Text('Media Remote'),
                ),
                ButtonSegment(
                  value: _MediaTabSection.pcControls,
                  icon: Icon(Icons.desktop_windows_rounded, size: 18),
                  label: Text('PC Controls'),
                ),
              ],
              selected: {_section},
              onSelectionChanged: (sel) {
                final next = sel.first;
                setState(() => _section = next);
                if (next == _MediaTabSection.pcControls && connected) {
                  controller.refreshOpenWindows();
                  controller.refreshCustomCommands();
                }
              },
            ),
            if (controller.lastFeedback != null) ...[
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: AppTheme.accentBlue,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          controller.lastFeedback!,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (_section == _MediaTabSection.media)
              _buildMediaRemote(controller, connected)
            else
              _buildPcControls(controller, connected),
          ],
        );
      },
    );
  }

  Widget _buildMediaRemote(MediaSystemController controller, bool connected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: AppTheme.heroGradient,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.borderSubtle),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Text(
                'Playback Control',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _RoundMediaButton(
                    icon: Icons.skip_previous_rounded,
                    label: 'Prev',
                    enabled: connected,
                    onPressed: () => controller.sendMediaAction('previous'),
                  ),
                  Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppTheme.accentGradient,
                      boxShadow: connected
                          ? [
                              BoxShadow(
                                color: AppTheme.accentPurple.withValues(alpha: 0.35),
                                blurRadius: 18,
                              ),
                            ]
                          : null,
                    ),
                    padding: const EdgeInsets.all(2),
                    child: FilledButton(
                      onPressed: connected
                          ? () => controller.sendMediaAction('play_pause')
                          : null,
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                      ),
                      child: const Icon(Icons.play_arrow_rounded, size: 38),
                    ),
                  ),
                  _RoundMediaButton(
                    icon: Icons.skip_next_rounded,
                    label: 'Next',
                    enabled: connected,
                    onPressed: () => controller.sendMediaAction('next'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: connected
                        ? () => controller.sendMediaAction('stop')
                        : null,
                    icon: const Icon(Icons.stop_rounded, size: 18),
                    label: const Text('Stop'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: connected
                        ? () => controller.sendMediaAction(
                              'fullscreen',
                              payload: {'target': 'player'},
                            )
                        : null,
                    icon: const Icon(Icons.fullscreen_rounded, size: 18),
                    label: const Text('Fullscreen'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Volume & Audio',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: connected
                            ? () => controller.sendMediaAction('volume_down')
                            : null,
                        icon: const Icon(Icons.volume_down_rounded),
                        label: const Text('Vol -'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: connected
                            ? () => controller.sendMediaAction('volume_mute')
                            : null,
                        icon: const Icon(Icons.volume_off_rounded),
                        label: const Text('Mute'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: connected
                            ? () => controller.sendMediaAction('volume_up')
                            : null,
                        icon: const Icon(Icons.volume_up_rounded),
                        label: const Text('Vol +'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Media Shortcuts',
          style: TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _ShortcutChip(
              label: 'Seek -10s',
              icon: Icons.replay_10_rounded,
              enabled: connected,
              onTap: () => controller.sendMediaAction(
                'shortcut',
                payload: {'name': 'seek_back_10'},
              ),
            ),
            _ShortcutChip(
              label: 'Seek +10s',
              icon: Icons.forward_10_rounded,
              enabled: connected,
              onTap: () => controller.sendMediaAction(
                'shortcut',
                payload: {'name': 'seek_forward_10'},
              ),
            ),
            _ShortcutChip(
              label: 'App Fullscreen (F11)',
              icon: Icons.fit_screen_rounded,
              enabled: connected,
              onTap: () => controller.sendMediaAction(
                'fullscreen',
                payload: {'target': 'app'},
              ),
            ),
            _ShortcutChip(
              label: 'Captions (C)',
              icon: Icons.closed_caption_rounded,
              enabled: connected,
              onTap: () => controller.sendMediaAction(
                'shortcut',
                payload: {'name': 'captions'},
              ),
            ),
            _ShortcutChip(
              label: 'Theater (T)',
              icon: Icons.width_wide_rounded,
              enabled: connected,
              onTap: () => controller.sendMediaAction(
                'shortcut',
                payload: {'name': 'theater'},
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPcControls(MediaSystemController controller, bool connected) {
    const apps = [
      (id: 'explorer', label: 'Explorer', icon: Icons.folder_rounded),
      (id: 'msedge', label: 'Edge', icon: Icons.public_rounded),
      (id: 'chrome', label: 'Chrome', icon: Icons.travel_explore_rounded),
      (id: 'notepad', label: 'Notepad', icon: Icons.edit_note_rounded),
      (id: 'calc', label: 'Calculator', icon: Icons.calculate_rounded),
      (id: 'settings', label: 'Settings', icon: Icons.settings_rounded),
      (id: 'taskmgr', label: 'Task Mgr', icon: Icons.monitor_heart_rounded),
      (id: 'terminal', label: 'Terminal', icon: Icons.terminal_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: connected ? controller.takeScreenshot : null,
                icon: const Icon(Icons.screenshot_monitor_rounded, size: 18),
                label: const Text('Screenshot'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: connected ? controller.switchWindowNext : null,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Alt + Tab'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Open Windows',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextButton.icon(
              onPressed: connected ? controller.refreshOpenWindows : null,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Refresh'),
            ),
          ],
        ),
        if (controller.loadingWindows)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (controller.openWindows.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Tap Refresh while connected to view and focus open Windows apps.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
              ),
            ),
          )
        else
          Card(
            child: Column(
              children: controller.openWindows.take(6).map((win) {
                return ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.tab_rounded,
                    size: 18,
                    color: AppTheme.accentBlue,
                  ),
                  title: Text(
                    win.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 16),
                  onTap: connected ? () => controller.focusWindow(win.hwnd) : null,
                );
              }).toList(growable: false),
            ),
          ),
        const SizedBox(height: 16),
        const Text(
          'Open Applications',
          style: TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.0,
          children: apps.map((app) {
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: connected ? () => controller.openApp(app.id) : null,
              child: Card(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(app.icon, color: AppTheme.accentPurple, size: 22),
                    const SizedBox(height: 6),
                    Text(
                      app.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            );
          }).toList(growable: false),
        ),
        if (controller.customCommands.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Allowlisted Custom Commands',
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          ...controller.customCommands.map(
            (cmd) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.playlist_play_rounded,
                    color: AppTheme.accentBlue,
                  ),
                  title: Text(cmd.label, style: const TextStyle(fontSize: 13)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: connected
                      ? () => _confirmAndRun(
                            title: 'Run Custom Command?',
                            message: 'Execute "${cmd.label}" on your Windows PC?',
                            confirmLabel: 'Run',
                            onConfirm: () => controller.runConfirmedCustomCommand(cmd),
                          )
                      : null,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        const Text(
          'Power & Lock (Confirmation Required)',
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
          childAspectRatio: 2.6,
          children: [
            _PowerActionButton(
              label: 'Lock PC',
              icon: Icons.lock_rounded,
              color: AppTheme.accentBlue,
              enabled: connected,
              onPressed: () => _confirmAndRun(
                title: 'Lock Windows PC?',
                message: 'Your Windows 11 session will lock immediately.',
                confirmLabel: 'Lock',
                onConfirm: () => controller.executeConfirmedPowerAction('lock'),
              ),
            ),
            _PowerActionButton(
              label: 'Sleep',
              icon: Icons.bedtime_rounded,
              color: AppTheme.accentPurple,
              enabled: connected,
              onPressed: () => _confirmAndRun(
                title: 'Put PC to Sleep?',
                message: 'Your Windows PC will enter Sleep mode.',
                confirmLabel: 'Sleep',
                onConfirm: () => controller.executeConfirmedPowerAction('sleep'),
              ),
            ),
            _PowerActionButton(
              label: 'Restart',
              icon: Icons.restart_alt_rounded,
              color: AppTheme.statusWarning,
              enabled: connected,
              onPressed: () => _confirmAndRun(
                title: 'Restart Windows PC?',
                message: 'Unsaved work on your PC may be lost. Restart in 5 seconds?',
                confirmLabel: 'Restart',
                isDestructive: true,
                onConfirm: () => controller.executeConfirmedPowerAction('restart'),
              ),
            ),
            _PowerActionButton(
              label: 'Shutdown',
              icon: Icons.power_settings_new_rounded,
              color: AppTheme.statusError,
              enabled: connected,
              onPressed: () => _confirmAndRun(
                title: 'Shutdown Windows PC?',
                message: 'Unsaved work on your PC may be lost. Shut down in 5 seconds?',
                confirmLabel: 'Shutdown',
                isDestructive: true,
                onConfirm: () => controller.executeConfirmedPowerAction('shutdown'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RoundMediaButton extends StatelessWidget {
  const _RoundMediaButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          onPressed: enabled ? onPressed : null,
          iconSize: 28,
          icon: Icon(icon),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}

class _ShortcutChip extends StatelessWidget {
  const _ShortcutChip({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 17, color: AppTheme.accentPurple),
      label: Text(label),
      onPressed: enabled ? onTap : null,
    );
  }
}

class _PowerActionButton extends StatelessWidget {
  const _PowerActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: enabled ? onPressed : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.45)),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}
