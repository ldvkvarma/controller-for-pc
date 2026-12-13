import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/app_constants.dart';
import 'providers/connection_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/main_shell_screen.dart';
import 'services/lan_pc_transport_gateway.dart';
import 'services/pc_transport_gateway.dart';
import 'services/storage_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PcRemoteControllerApp());
}

/// Root application widget configuring providers, LAN gateway, and Material 3 dark theme.
class PcRemoteControllerApp extends StatelessWidget {
  const PcRemoteControllerApp({
    super.key,
    this.storage,
    this.gateway,
  });

  final AppStorage? storage;
  final PcTransportGateway? gateway;

  @override
  Widget build(BuildContext context) {
    final resolvedStorage = storage ?? PlatformAppStorage();
    final resolvedGateway = gateway ?? LanPcTransportGateway();

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider(storage: resolvedStorage)..load(),
        ),
        ChangeNotifierProvider<ConnectionProvider>(
          create: (ctx) {
            final settings = ctx.read<SettingsProvider>();
            return ConnectionProvider(
              storage: resolvedStorage,
              gateway: resolvedGateway,
              isAutoReconnectEnabled: () => settings.autoReconnect,
            )..initialize();
          },
        ),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme(),
        home: const MainShellScreen(),
      ),
    );
  }
}
