import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:web_socket_channel/io.dart';

import '../core/app_constants.dart';
import '../models/pc_device.dart';
import '../models/pc_telemetry.dart';
import 'pc_transport_gateway.dart';
import 'udp_discovery_service.dart';

/// Production LAN gateway using UDP broadcast discovery and pinned TLS WebSocket (wss://).
class LanPcTransportGateway implements PcTransportGateway {
  LanPcTransportGateway({
    UdpDiscoveryService? discoveryService,
  }) : _discovery = discoveryService ?? UdpDiscoveryService();

  static const Duration _connectTimeout = Duration(seconds: 6);
  static const Duration _handshakeTimeout = Duration(seconds: 6);
  static const Duration _heartbeatTimeout = Duration(seconds: 15);

  final UdpDiscoveryService _discovery;
  final StreamController<PcTransportEvent> _eventController =
      StreamController<PcTransportEvent>.broadcast();

  IOWebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _heartbeatTimer;
  DateTime _lastInboundAt = DateTime.now();
  bool _closingIntentionally = false;
  int _heartbeatTick = 0;
  int _reqCounter = 0;

  Completer<Map<String, dynamic>>? _helloCompleter;
  Completer<Map<String, dynamic>>? _pairCompleter;
  Completer<Map<String, dynamic>>? _authCompleter;
  final Map<String, Completer<Map<String, dynamic>>> _pendingRequests = {};

  @override
  Stream<PcTransportEvent> get events => _eventController.stream;

  @override
  Future<List<DiscoveredPc>> scanLan({
    Duration timeout = AppConstants.discoveryTimeout,
  }) {
    return _discovery.scan(timeout: timeout);
  }

  @override
  Future<PairingSuccess> connectAndPair({
    required String ipAddress,
    required int port,
    required bool useTls,
    required String pin,
    required String deviceName,
    String? expectedFingerprint,
  }) async {
    final capturedFingerprint = await _openSocket(
      ipAddress: ipAddress,
      port: port,
      useTls: useTls,
      expectedFingerprint: expectedFingerprint,
    );

    try {
      await _waitForHello();

      final reqId = _nextReqId('pair');
      _pairCompleter = Completer<Map<String, dynamic>>();
      _sendRaw({
        'id': reqId,
        'type': 'pair',
        'payload': {
          'pin': pin,
          'device_name': deviceName,
        },
      });

      final response = await _pairCompleter!.future.timeout(
        _handshakeTimeout,
        onTimeout: () => throw const TransportException(
          'PAIR_TIMEOUT',
          'PC did not respond to pairing request in time.',
        ),
      );

      if (response['ok'] != true) {
        final err = response['error'] as Map<String, dynamic>?;
        throw TransportException(
          err?['code'] as String? ?? 'PAIR_FAILED',
          err?['message'] as String? ?? 'Pairing rejected by Windows PC.',
        );
      }

      final data = response['data'] as Map<String, dynamic>? ?? const {};
      final resolvedFp = (expectedFingerprint != null && expectedFingerprint.isNotEmpty)
          ? expectedFingerprint.toUpperCase()
          : (capturedFingerprint ?? '');

      _startHeartbeat();

      return PairingSuccess(
        deviceId: data['device_id'] as String? ?? '',
        deviceToken: data['device_token'] as String? ?? '',
        hostname: data['hostname'] as String? ?? 'Windows PC',
        certFingerprint: resolvedFp,
      );
    } catch (err) {
      await _closeSocket(intentional: true);
      if (err is TransportException) rethrow;
      throw TransportException('PAIR_ERROR', err.toString());
    } finally {
      _pairCompleter = null;
    }
  }

  @override
  Future<String> connectAndAuthenticate({
    required String ipAddress,
    required int port,
    required bool useTls,
    required String deviceId,
    required String deviceToken,
    String? expectedFingerprint,
  }) async {
    await _openSocket(
      ipAddress: ipAddress,
      port: port,
      useTls: useTls,
      expectedFingerprint: expectedFingerprint,
    );

    try {
      await _waitForHello();

      final reqId = _nextReqId('auth');
      _authCompleter = Completer<Map<String, dynamic>>();
      _sendRaw({
        'id': reqId,
        'type': 'auth',
        'payload': {
          'device_id': deviceId,
          'device_token': deviceToken,
        },
      });

      final response = await _authCompleter!.future.timeout(
        _handshakeTimeout,
        onTimeout: () => throw const TransportException(
          'AUTH_TIMEOUT',
          'PC did not respond to authentication request in time.',
        ),
      );

      if (response['ok'] != true) {
        final err = response['error'] as Map<String, dynamic>?;
        throw TransportException(
          err?['code'] as String? ?? 'AUTH_FAILED',
          err?['message'] as String? ?? 'Authentication rejected by Windows PC.',
        );
      }

      final data = response['data'] as Map<String, dynamic>? ?? const {};
      _startHeartbeat();
      return data['hostname'] as String? ?? 'Windows PC';
    } catch (err) {
      await _closeSocket(intentional: true);
      if (err is TransportException) rethrow;
      throw TransportException('AUTH_ERROR', err.toString());
    } finally {
      _authCompleter = null;
    }
  }

  @override
  Future<void> sendCommand({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    String? requestId,
  }) async {
    if (_channel == null) {
      throw const TransportException('NOT_CONNECTED', 'Not connected to Windows PC.');
    }
    _sendRaw({
      if (requestId != null) 'id': requestId,
      'type': type,
      if (action.isNotEmpty) 'action': action,
      'payload': payload,
    });
  }

  @override
  Future<Map<String, dynamic>?> sendRequest({
    required String type,
    String action = '',
    Map<String, dynamic> payload = const {},
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (_channel == null) {
      throw const TransportException('NOT_CONNECTED', 'Not connected to Windows PC.');
    }
    final reqId = _nextReqId('req');
    final completer = Completer<Map<String, dynamic>>();
    _pendingRequests[reqId] = completer;

    _sendRaw({
      'id': reqId,
      'type': type,
      if (action.isNotEmpty) 'action': action,
      'payload': payload,
    });

    try {
      final response = await completer.future.timeout(
        timeout,
        onTimeout: () => throw const TransportException(
          'REQUEST_TIMEOUT',
          'Windows PC did not respond in time.',
        ),
      );
      if (response['ok'] != true) {
        final err = response['error'] as Map<String, dynamic>?;
        throw TransportException(
          err?['code'] as String? ?? 'REQUEST_FAILED',
          err?['message'] as String? ?? 'Command failed on Windows PC.',
        );
      }
      return response['data'] as Map<String, dynamic>?;
    } finally {
      _pendingRequests.remove(reqId);
    }
  }

  @override
  Future<void> requestTelemetry() async {
    if (_channel == null) return;
    _sendRaw({
      'id': _nextReqId('tel'),
      'type': 'telemetry',
      'action': 'get',
    });
  }

  @override
  Future<void> emergencyDisconnect() async {
    if (_channel != null) {
      try {
        _sendRaw({'type': 'emergency_disconnect'});
        await Future<void>.delayed(const Duration(milliseconds: 25));
      } catch (_) {}
    }
    await _closeSocket(intentional: true);
  }

  @override
  Future<void> dispose() async {
    await _closeSocket(intentional: true);
    await _eventController.close();
  }

  Future<String?> _openSocket({
    required String ipAddress,
    required int port,
    required bool useTls,
    String? expectedFingerprint,
  }) async {
    await _closeSocket(intentional: true);
    _closingIntentionally = false;
    _helloCompleter = Completer<Map<String, dynamic>>();

    String? capturedFingerprint;
    bool fingerprintMismatch = false;
    final normalizedExpected = expectedFingerprint?.trim().toUpperCase();

    final httpClient = HttpClient()..connectionTimeout = _connectTimeout;
    if (useTls) {
      httpClient.badCertificateCallback = (X509Certificate cert, String host, int p) {
        final actualFp = sha256.convert(cert.der).toString().toUpperCase();
        capturedFingerprint = actualFp;
        if (normalizedExpected != null && normalizedExpected.isNotEmpty) {
          final matches = actualFp == normalizedExpected;
          if (!matches) {
            fingerprintMismatch = true;
          }
          return matches;
        }
        return true;
      };
    }

    final scheme = useTls ? 'wss' : 'ws';
    final uri = '$scheme://$ipAddress:$port';

    try {
      final ws = await WebSocket.connect(uri, customClient: httpClient)
          .timeout(_connectTimeout);
      final channel = IOWebSocketChannel(ws);
      _channel = channel;
      _lastInboundAt = DateTime.now();

      _socketSub = channel.stream.listen(
        _onSocketMessage,
        onError: (Object error) {
          _handleSocketClosed(
            reason: 'Connection error: $error',
            wasError: true,
          );
        },
        onDone: () {
          _handleSocketClosed(
            reason: 'Disconnected from Windows PC.',
            wasError: !_closingIntentionally,
          );
        },
        cancelOnError: true,
      );

      return capturedFingerprint;
    } on HandshakeException {
      if (fingerprintMismatch) {
        throw const TransportException(
          'TLS_PIN_MISMATCH',
          'PC TLS certificate changed or does not match paired fingerprint. Re-pair using PIN.',
        );
      }
      throw const TransportException(
        'TLS_HANDSHAKE_FAILED',
        'TLS handshake with Windows PC failed.',
      );
    } on TimeoutException {
      throw TransportException(
        'CONNECT_TIMEOUT',
        'Timed out connecting to $ipAddress:$port. Check Wi-Fi, Private network profile, and Firewall.',
      );
    } on SocketException catch (exc) {
      throw TransportException(
        'SOCKET_ERROR',
        'Cannot reach $ipAddress:$port (${exc.message}).',
      );
    } finally {
      httpClient.close(force: false);
    }
  }

  Future<void> _waitForHello() async {
    final completer = _helloCompleter;
    if (completer == null) return;
    try {
      await completer.future.timeout(
        _handshakeTimeout,
        onTimeout: () => throw const TransportException(
          'HELLO_TIMEOUT',
          'PC server did not send protocol greeting in time.',
        ),
      );
    } finally {
      _helloCompleter = null;
    }
  }

  void _onSocketMessage(dynamic raw) {
    _lastInboundAt = DateTime.now();
    if (raw is! String) return;

    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      msg = decoded;
    } catch (_) {
      return;
    }

    final msgId = msg['id'] as String?;
    if (msgId != null) {
      final pending = _pendingRequests.remove(msgId);
      if (pending != null && !pending.isCompleted) {
        pending.complete(msg);
        return;
      }
    }

    final type = msg['type'] as String? ?? '';
    switch (type) {
      case 'hello':
        if (_helloCompleter != null && !_helloCompleter!.isCompleted) {
          _helloCompleter!.complete(msg);
        }
      case 'pair_result':
        if (_pairCompleter != null && !_pairCompleter!.isCompleted) {
          _pairCompleter!.complete(msg);
        }
      case 'auth_result':
        if (_authCompleter != null && !_authCompleter!.isCompleted) {
          _authCompleter!.complete(msg);
        }
      case 'ping':
        final payload = msg['payload'] as Map<String, dynamic>?;
        _sendRaw({
          'type': 'pong',
          if (msg['id'] != null) 'id': msg['id'],
          'payload': {'ts': msg['ts'] ?? payload?['ts']},
        });
      case 'pong':
        final ts = (msg['ts'] as num?)?.toInt();
        if (ts != null) {
          final rtt = (DateTime.now().millisecondsSinceEpoch - ts).toDouble();
          if (rtt >= 0 && rtt < 10000 && !_eventController.isClosed) {
            _eventController.add(PcLatencyEvent(rtt));
          }
        }
      case 'telemetry':
        if (msg['ok'] == true && msg['data'] is Map<String, dynamic>) {
          final telemetry = PcTelemetry.fromJson(msg['data'] as Map<String, dynamic>);
          if (!_eventController.isClosed) {
            _eventController.add(PcTelemetryEvent(telemetry));
          }
        }
      case 'error':
        if (_pairCompleter != null && !_pairCompleter!.isCompleted) {
          _pairCompleter!.complete(msg);
        } else if (_authCompleter != null && !_authCompleter!.isCompleted) {
          _authCompleter!.complete(msg);
        }
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTick = 0;
    _heartbeatTimer = Timer.periodic(AppConstants.heartbeatInterval, (_) {
      if (_channel == null) return;
      if (DateTime.now().difference(_lastInboundAt) > _heartbeatTimeout) {
        _handleSocketClosed(
          reason: 'PC heartbeat timed out.',
          wasError: true,
        );
        unawaited(_closeSocket(intentional: true));
        return;
      }

      _sendRaw({
        'id': _nextReqId('hb'),
        'type': 'ping',
        'payload': {'ts': DateTime.now().millisecondsSinceEpoch},
      });

      _heartbeatTick++;
      if (_heartbeatTick % 2 == 0) {
        unawaited(requestTelemetry());
      }
    });
  }

  void _handleSocketClosed({
    required String reason,
    required bool wasError,
  }) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _channel = null;

    if (_helloCompleter != null && !_helloCompleter!.isCompleted) {
      _helloCompleter!.completeError(TransportException('DISCONNECTED', reason));
    }
    if (_pairCompleter != null && !_pairCompleter!.isCompleted) {
      _pairCompleter!.completeError(TransportException('DISCONNECTED', reason));
    }
    if (_authCompleter != null && !_authCompleter!.isCompleted) {
      _authCompleter!.completeError(TransportException('DISCONNECTED', reason));
    }
    for (final pending in _pendingRequests.values) {
      if (!pending.isCompleted) {
        pending.completeError(TransportException('DISCONNECTED', reason));
      }
    }
    _pendingRequests.clear();

    if (!_closingIntentionally && !_eventController.isClosed) {
      _eventController.add(
        PcDisconnectedEvent(reason: reason, wasError: wasError),
      );
    }
  }

  Future<void> _closeSocket({required bool intentional}) async {
    _closingIntentionally = intentional;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _socketSub?.cancel();
    _socketSub = null;
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      try {
        await ch.sink.close();
      } catch (_) {}
    }
  }

  void _sendRaw(Map<String, dynamic> data) {
    final ch = _channel;
    if (ch == null) return;
    ch.sink.add(jsonEncode(data));
  }

  String _nextReqId(String prefix) {
    _reqCounter++;
    return '${prefix}_$_reqCounter';
  }
}
