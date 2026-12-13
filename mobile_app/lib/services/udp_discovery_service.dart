import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/app_constants.dart';
import '../models/pc_device.dart';

/// Discovers Windows PC Remote Controller servers on the local Wi-Fi/Ethernet subnet.
class UdpDiscoveryService {
  UdpDiscoveryService({
    this.discoveryPort = AppConstants.discoveryUdpPort,
    this.targetHostsOverride,
  });

  final int discoveryPort;

  /// Optional explicit broadcast/probe hosts (useful in loopback tests).
  final List<InternetAddress>? targetHostsOverride;

  Future<List<DiscoveredPc>> scan({
    Duration timeout = AppConstants.discoveryTimeout,
  }) async {
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      0,
      reuseAddress: true,
    );
    socket.broadcastEnabled = true;

    final foundByIp = <String, DiscoveredPc>{};
    final completer = Completer<void>();

    final sub = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      Datagram? datagram;
      while ((datagram = socket.receive()) != null) {
        final pc = _parseOffer(datagram!);
        if (pc != null) {
          foundByIp[pc.ipAddress] = pc;
        }
      }
    });

    final targets = targetHostsOverride ?? await _resolveBroadcastTargets();
    final probeBytes = utf8.encode(
      jsonEncode({'type': 'pcrc_discover', 'version': 1}),
    );

    void sendProbes() {
      for (final target in targets) {
        try {
          socket.send(probeBytes, target, discoveryPort);
        } catch (_) {
          // Ignore unreachable interface broadcast errors
        }
      }
    }

    sendProbes();
    final retryTimer = Timer(const Duration(milliseconds: 800), sendProbes);
    final timeoutTimer = Timer(timeout, () {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });

    try {
      await completer.future;
    } finally {
      retryTimer.cancel();
      timeoutTimer.cancel();
      await sub.cancel();
      socket.close();
    }

    return foundByIp.values.toList(growable: false);
  }

  DiscoveredPc? _parseOffer(Datagram datagram) {
    try {
      final raw = utf8.decode(datagram.data);
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['type'] != 'pcrc_offer') return null;
      return DiscoveredPc.fromOfferJson(decoded, datagram.address.address);
    } catch (_) {
      return null;
    }
  }

  Future<List<InternetAddress>> _resolveBroadcastTargets() async {
    final targets = <String, InternetAddress>{
      '255.255.255.255': InternetAddress('255.255.255.255'),
    };

    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final parts = addr.address.split('.');
          if (parts.length == 4) {
            final subnetBroadcast = '${parts[0]}.${parts[1]}.${parts[2]}.255';
            targets[subnetBroadcast] = InternetAddress(subnetBroadcast);
          }
        }
      }
    } catch (_) {
      // Fallback to global 255.255.255.255 already present
    }

    return targets.values.toList(growable: false);
  }
}
