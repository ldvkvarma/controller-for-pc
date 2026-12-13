import 'package:material_ui/material_ui.dart';

import '../models/controller_profile.dart';
import '../theme/app_theme.dart';
import 'glow_card.dart';

/// Quick-access controller launch grid displayed on the Home screen.
class QuickAccessGrid extends StatelessWidget {
  const QuickAccessGrid({
    super.key,
    required this.onSelectTab,
  });

  final ValueChanged<int> onSelectTab;

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        label: 'Touchpad',
        subtitle: 'Mouse & scroll',
        icon: Icons.mouse_rounded,
        color: AppTheme.accentPurple,
        tab: 1,
      ),
      (
        label: 'Keyboard',
        subtitle: 'Keys & shortcuts',
        icon: Icons.keyboard_rounded,
        color: AppTheme.accentBlue,
        tab: 2,
      ),
      (
        label: 'Gamepad',
        subtitle: 'Xbox & WASD',
        icon: Icons.sports_esports_rounded,
        color: AppTheme.accentPurple,
        tab: 3,
      ),
      (
        label: 'Media',
        subtitle: 'Play & volume',
        icon: Icons.play_circle_fill_rounded,
        color: AppTheme.accentBlue,
        tab: 4,
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.05,
      children: items.map((item) {
        return TactilePressScale(
          borderRadius: BorderRadius.circular(18),
          onTap: () => onSelectTab(item.tab),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(item.icon, color: item.color, size: 22),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }
}

/// Recently used controller profile cards on the Home dashboard.
class RecentProfilesList extends StatelessWidget {
  const RecentProfilesList({
    super.key,
    required this.profileIds,
    required this.onSelectProfile,
  });

  final List<String> profileIds;
  final ValueChanged<ControllerProfile> onSelectProfile;

  @override
  Widget build(BuildContext context) {
    final lookup = {
      for (final p in ControllerProfile.defaults) p.id: p,
    };
    final resolved = profileIds
        .map((id) => lookup[id])
        .whereType<ControllerProfile>()
        .toList(growable: false);
    final items = resolved.isNotEmpty ? resolved : ControllerProfile.defaults;

    return Column(
      children: items.map((profile) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TactilePressScale(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onSelectProfile(profile),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.accentBlue.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        profile.badge,
                        style: const TextStyle(
                          color: AppTheme.accentBlue,
                          fontWeight: FontWeight.w600,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            profile.subtitle,
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(growable: false),
    );
  }
}
