import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pc_remote_controller/models/pc_telemetry.dart';
import 'package:pc_remote_controller/services/lan_pc_transport_gateway.dart';
import 'package:pc_remote_controller/services/pc_transport_gateway.dart';
import 'package:pc_remote_controller/services/udp_discovery_service.dart';

void main() {
  test('UdpDiscoveryService discovers local PC offer', () async {
    final responder = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    final sub = responder.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dgram = responder.receive();
      if (dgram == null) return;
      final msg = jsonDecode(utf8.decode(dgram.data)) as Map<String, dynamic>;
      if (msg['type'] == 'pcrc_discover') {
        final offer = jsonEncode({
          'type': 'pcrc_offer',
          'version': 1,
          'hostname': 'Desktop-PC',
          'lan_ips': ['192.168.1.100'],
          'ws_port': 8765,
          'tls': true,
          'cert_fingerprint': 'FINGERPRINT123',
          'pairing_active': true,
        });
        responder.send(utf8.encode(offer), dgram.address, dgram.port);
      }
    });

    try {
      final service = UdpDiscoveryService(
        discoveryPort: responder.port,
        targetHostsOverride: [InternetAddress.loopbackIPv4],
      );
      final found = await service.scan(timeout: const Duration(milliseconds: 500));
      expect(found.length, 1);
      expect(found.first.hostname, 'Desktop-PC');
      expect(found.first.wsPort, 8765);
      expect(found.first.certFingerprint, 'FINGERPRINT123');
      expect(found.first.pairingActive, isTrue);
    } finally {
      await sub.cancel();
      responder.close();
    }
  });

  test('LanPcTransportGateway pairs, authenticates, receives telemetry & disconnects', () async {
    final httpServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final receivedTypes = <String>[];
    final emergencyCompleter = Completer<void>();

    final serverSub = httpServer.transform(WebSocketTransformer()).listen((ws) {
      ws.add(jsonEncode({
        'type': 'hello',
        'version': 1,
        'hostname': 'Desktop-PC',
        'tls': false,
        'auth_required': true,
      }));

      ws.listen((raw) {
        final msg = jsonDecode(raw as String) as Map<String, dynamic>;
        final type = msg['type'] as String;
        receivedTypes.add(type);
        if (type == 'emergency_disconnect' && !emergencyCompleter.isCompleted) {
          emergencyCompleter.complete();
        }

        if (type == 'pair') {
          ws.add(jsonEncode({
            'type': 'pair_result',
            'ok': true,
            'id': msg['id'],
            'data': {
              'device_id': 'dev_abc',
              'device_token': 'tok_xyz',
              'hostname': 'Desktop-PC',
            },
          }));
        } else if (type == 'auth') {
          ws.add(jsonEncode({
            'type': 'auth_result',
            'ok': true,
            'id': msg['id'],
            'data': {
              'device_id': 'dev_abc',
              'device_name': 'Android-Test',
              'hostname': 'Desktop-PC',
            },
          }));
        } else if (type == 'telemetry') {
          ws.add(jsonEncode({
            'type': 'telemetry',
            'ok': true,
            'id': msg['id'],
            'data': {
              'hostname': 'Desktop-PC',
              'os': 'Windows 11',
              'lan_ips': ['192.168.1.100'],
              'cpu_percent': 12.5,
              'memory_percent': 48.0,
              'battery': null,
              'xinput_available': false,
              'uptime_sec': 120,
            },
          }));
        }
      });
    });

    final gateway = LanPcTransportGateway();
    final telemetryCompleter = Completer<PcTelemetry>();
    final eventSub = gateway.events.listen((ev) {
      if (ev is PcTelemetryEvent && !telemetryCompleter.isCompleted) {
        telemetryCompleter.complete(ev.telemetry);
      }
    });

    try {
      final pairResult = await gateway.connectAndPair(
        ipAddress: '127.0.0.1',
        port: httpServer.port,
        useTls: false,
        pin: '850664',
        deviceName: 'Android-Test',
      );
      expect(pairResult.deviceId, 'dev_abc');
      expect(pairResult.deviceToken, 'tok_xyz');
      expect(pairResult.hostname, 'Desktop-PC');

      await gateway.requestTelemetry();
      final telemetry = await telemetryCompleter.future.timeout(const Duration(seconds: 2));
      expect(telemetry.hostname, 'Desktop-PC');
      expect(telemetry.cpuPercent, 12.5);
      expect(telemetry.hasBattery, isFalse);

      await gateway.emergencyDisconnect();
      await emergencyCompleter.future.timeout(const Duration(seconds: 2));
      expect(receivedTypes, contains('emergency_disconnect'));

      final host = await gateway.connectAndAuthenticate(
        ipAddress: '127.0.0.1',
        port: httpServer.port,
        useTls: false,
        deviceId: 'dev_abc',
        deviceToken: 'tok_xyz',
      );
      expect(host, 'Desktop-PC');
      await gateway.emergencyDisconnect();
    } finally {
      await eventSub.cancel();
      await gateway.dispose();
      await serverSub.cancel();
      await httpServer.close(force: true);
    }
  });
}
