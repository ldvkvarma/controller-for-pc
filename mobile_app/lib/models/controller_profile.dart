/// Controller mode/profile presets displayed on the Home screen.
class ControllerProfile {
  const ControllerProfile({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.tabIndex,
    required this.badge,
  });

  final String id;
  final String name;
  final String subtitle;
  final int tabIndex;
  final String badge;

  static const List<ControllerProfile> defaults = [
    ControllerProfile(
      id: 'precision_mouse',
      name: 'Precision Trackpad',
      subtitle: 'Smooth cursor, scroll & drag-drop',
      tabIndex: 1,
      badge: 'Mouse',
    ),
    ControllerProfile(
      id: 'xbox_xinput',
      name: 'Xbox XInput Gamepad',
      subtitle: 'Virtual Xbox 360 sticks & triggers',
      tabIndex: 3,
      badge: 'Gaming',
    ),
    ControllerProfile(
      id: 'wasd_fps',
      name: 'WASD + Mouse Aim',
      subtitle: 'Keyboard gaming emulation profile',
      tabIndex: 3,
      badge: 'WASD',
    ),
    ControllerProfile(
      id: 'couch_media',
      name: 'Couch Media Deck',
      subtitle: 'Playback, volume & fullscreen',
      tabIndex: 4,
      badge: 'Media',
    ),
  ];
}
