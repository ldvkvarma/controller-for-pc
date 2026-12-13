import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/app_constants.dart';
import '../providers/connection_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/glow_card.dart';
import '../widgets/status_badge.dart';
import 'gaming_screen.dart';
import 'home_screen.dart';
import 'keyboard_screen.dart';
import 'media_screen.dart';
import 'mouse_screen.dart';
import 'settings_screen.dart';

/// Main 6-tab Material 3 navigation shell for PC Remote Controller.
class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _selectedIndex = 0;
  AppLifecycleListener? _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onPause: _releaseOnBackground,
      onDetach: _releaseOnBackground,
    );
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    super.dispose();
  }

  void _releaseOnBackground() {
    if (!mounted) return;
    final connection = context.read<ConnectionProvider>();
    if (connection.isConnected) {
      connection.releaseHeldInputs();
    }
  }

  void _selectTab(int index) {
    if (index < 0 || index > 5) return;
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final connection = context.watch<ConnectionProvider>();

    final screens = <Widget>[
      HomeScreen(onNavigateToTab: _selectTab),
      MouseScreen(onGoHome: () => _selectTab(0)),
      KeyboardScreen(onGoHome: () => _selectTab(0)),
      GamingScreen(onGoHome: () => _selectTab(0)),
      MediaScreen(onGoHome: () => _selectTab(0)),
      const SettingsScreen(),
    ];

    final isGamingFullscreen = _selectedIndex == 3;

    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedIndex != 0) {
          _selectTab(0);
        }
      },
      child: Scaffold(
        appBar: isGamingFullscreen
            ? null
            : AppBar(
                title: const Row(
                  children: [
                    AppLogoBadge(),
                    SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        AppConstants.appName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ],
                ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: ConnectionStatusBadge(
                      phase: connection.phase,
                      compact: true,
                    ),
                  ),
                  if (connection.isConnected)
                    IconButton(
                      tooltip: 'Emergency Disconnect',
                      onPressed: connection.emergencyDisconnect,
                      icon: const Icon(
                        Icons.power_settings_new_rounded,
                        color: AppTheme.statusError,
                      ),
                    ),
                ],
              ),
        body: SafeArea(
          child: IndexedStack(
            index: _selectedIndex,
            children: screens,
          ),
        ),
        bottomNavigationBar: isGamingFullscreen
            ? null
            : DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppTheme.borderSubtle, width: 1),
                  ),
                ),
                child: NavigationBar(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _selectTab,
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.dashboard_outlined),
                      selectedIcon: Icon(Icons.dashboard_rounded),
                      label: 'Home',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.mouse_outlined),
                      selectedIcon: Icon(Icons.mouse_rounded),
                      label: 'Mouse',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.keyboard_outlined),
                      selectedIcon: Icon(Icons.keyboard_rounded),
                      label: 'Keyboard',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.sports_esports_outlined),
                      selectedIcon: Icon(Icons.sports_esports_rounded),
                      label: 'Gaming',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.play_circle_outline_rounded),
                      selectedIcon: Icon(Icons.play_circle_fill_rounded),
                      label: 'Media',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.tune_outlined),
                      selectedIcon: Icon(Icons.tune_rounded),
                      label: 'Settings',
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
