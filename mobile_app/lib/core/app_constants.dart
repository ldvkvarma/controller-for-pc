/// Global network and protocol constants for PC Remote Controller.
class AppConstants {
  AppConstants._();

  static const String appName = 'Controller';
  static const int defaultWsPort = 8765;
  static const int discoveryUdpPort = 47821;
  static const Duration discoveryTimeout = Duration(seconds: 3);
  static const Duration heartbeatInterval = Duration(seconds: 5);
  static const Duration reconnectDelay = Duration(seconds: 2);
}
