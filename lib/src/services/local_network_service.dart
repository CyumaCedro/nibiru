import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../models/mesh_event.dart';
import '../models/peer_info.dart';
import '../models/sync_models.dart';

typedef SyncRequestHandler = Future<SyncResponse> Function(SyncRequest request);
typedef PeerDiscoveryHandler = Future<void> Function(List<PeerInfo> peers);

class LocalNetworkService {
  static const MethodChannel _networkChannel = MethodChannel('glyphmesh/network');
  static final InternetAddress _multicastGroup = InternetAddress('239.255.42.99');
  static final InternetAddress _emulatorRelayHost = InternetAddress('10.0.2.2');
  static const int _discoveryPort = 45454;
  static const int _relayPort = 45455;

  RawDatagramSocket? _discoverySocket;
  ServerSocket? _serverSocket;
  Timer? _beaconTimer;
  Timer? _relayRetryTimer;
  Socket? _relaySocket;
  StreamSubscription<String>? _relaySubscription;
  final Map<String, PeerInfo> _peers = <String, PeerInfo>{};
  final Map<String, PeerInfo> _relayPeers = <String, PeerInfo>{};
  final Map<String, Completer<Map<String, dynamic>>> _relayPending =
      <String, Completer<Map<String, dynamic>>>{};
  SyncRequestHandler? _syncHandler;
  PeerDiscoveryHandler? _peerDiscoveryHandler;
  String? _peerId;
  String? _alias;
  int? _tcpPort;
  bool _isEmulator = false;
  bool _disposed = false;
  int _requestCounter = 0;

  Future<void> initialize({
    required String peerId,
    required String alias,
    required SyncRequestHandler onSyncRequest,
    required PeerDiscoveryHandler onPeersChanged,
  }) async {
    _peerId = peerId;
    _alias = alias;
    _syncHandler = onSyncRequest;
    _peerDiscoveryHandler = onPeersChanged;
    _disposed = false;
    _isEmulator = await _detectEmulator();

    _serverSocket ??= await ServerSocket.bind(InternetAddress.anyIPv4, 0, shared: true);
    _tcpPort = _serverSocket!.port;
    unawaited(_listenForTcpRequests());

    _beaconTimer?.cancel();
    if (!_isEmulator) {
      await _acquireMulticastAccess();

      _discoverySocket ??= await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _discoveryPort,
        reuseAddress: true,
      );
      _discoverySocket!
        ..broadcastEnabled = true
        ..multicastLoopback = true
        ..joinMulticast(_multicastGroup)
        ..listen(_handleDiscoveryEvent);

      _beaconTimer = Timer.periodic(const Duration(seconds: 3), (_) => _broadcastBeacon());
      _broadcastBeacon();
    }

    if (_isEmulator) {
      unawaited(_connectRelay());
    }
  }

  List<PeerInfo> discoveredPeers() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final merged = <String, PeerInfo>{};
    for (final peer in _peers.values) {
      if (now - peer.lastSeen < const Duration(seconds: 15).inMilliseconds) {
        merged['${peer.transport.name}:${peer.peerId}'] = peer;
      }
    }
    for (final peer in _relayPeers.values) {
      if (now - peer.lastSeen < const Duration(seconds: 15).inMilliseconds) {
        merged['${peer.transport.name}:${peer.peerId}'] = peer;
      }
    }
    return merged.values.toList()..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));
  }

  Future<void> handshake(PeerInfo peer) async {
    if (peer.transport == PeerTransport.relay) {
      await _relayRoundTrip(
        type: 'HANDSHAKE_PROXY',
        targetPeerId: peer.peerId,
        payload: <String, dynamic>{
          'peerId': _peerId,
          'alias': _alias,
          'transport': 'relay',
        },
      );
      return;
    }

    if (peer.address == null || peer.port == null) {
      throw StateError('LAN peer is missing address metadata.');
    }

    final socket = await Socket.connect(peer.address!, peer.port!);
    try {
      final lines = socket.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter());
      socket.writeln(jsonEncode(<String, dynamic>{
        'type': 'HANDSHAKE',
        'peerId': _peerId,
        'alias': _alias,
        'transport': 'lan',
      }));
      await socket.flush();
      await lines.first;
    } finally {
      await socket.close();
    }
  }

  Future<Map<String, dynamic>> sync(PeerInfo peer, SyncRequest request) async {
    if (peer.transport == PeerTransport.relay) {
      return _relayRoundTrip(
        type: 'SYNC_PROXY',
        targetPeerId: peer.peerId,
        payload: request.toJson(),
      );
    }

    if (peer.address == null || peer.port == null) {
      throw StateError('LAN peer is missing address metadata.');
    }

    final socket = await Socket.connect(peer.address!, peer.port!);
    try {
      final lines = socket.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter());
      socket.writeln(jsonEncode(<String, dynamic>{
        'type': 'HANDSHAKE',
        'peerId': _peerId,
        'alias': _alias,
        'transport': 'lan',
      }));
      await socket.flush();
      await lines.first;

      socket.writeln(jsonEncode(request.toJson()));
      await socket.flush();
      final responseLine = await lines.first;
      return jsonDecode(responseLine) as Map<String, dynamic>;
    } finally {
      await socket.close();
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _beaconTimer?.cancel();
    _relayRetryTimer?.cancel();
    for (final pending in _relayPending.values) {
      if (!pending.isCompleted) {
        pending.completeError(StateError('Relay disconnected.'));
      }
    }
    _relayPending.clear();
    await _relaySubscription?.cancel();
    await _relaySocket?.close();
    _discoverySocket?.leaveMulticast(_multicastGroup);
    _discoverySocket?.close();
    await _serverSocket?.close();
    await _releaseMulticastAccess();
  }

  Future<void> _listenForTcpRequests() async {
    await for (final socket in _serverSocket!) {
      unawaited(_handleTcpClient(socket));
    }
  }

  Future<void> _handleTcpClient(Socket socket) async {
    final lines = socket.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter());
    try {
      await for (final line in lines) {
        final json = jsonDecode(line) as Map<String, dynamic>;
        final type = json['type'] as String?;
        if (type == 'HANDSHAKE') {
          socket.writeln(jsonEncode(<String, dynamic>{
            'type': 'HANDSHAKE_ACK',
            'peerId': _peerId,
            'alias': _alias,
            'transport': 'lan',
            'port': _tcpPort,
          }));
          await socket.flush();
          continue;
        }

        if (type == 'SYNC_REQUEST') {
          final handler = _syncHandler;
          if (handler == null) {
            throw StateError('No sync handler registered.');
          }
          final response = await handler(
            SyncRequest(
              peerId: json['peerId'] as String,
              since: (json['since'] as num).toInt(),
              lastKnownEventId: json['lastKnownEventId'] as String?,
              offeredEvents: ((json['offeredEvents'] as List<dynamic>? ?? const <dynamic>[])
                  .cast<Map<dynamic, dynamic>>()
                  .map((item) => MeshEvent.fromEnvelopeJson(Map<String, dynamic>.from(item)))
                  .toList()),
            ),
          );
          socket.writeln(jsonEncode(response.toJson()));
          await socket.flush();
        }
      }
    } finally {
      await socket.close();
    }
  }

  void _handleDiscoveryEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) {
      return;
    }
    try {
      final datagram = _discoverySocket?.receive();
      if (datagram == null) {
        return;
      }

      final decoded = jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;
      final peerId = decoded['peerId'] as String;
      if (peerId == _peerId) {
        return;
      }

      _peers[peerId] = PeerInfo(
        peerId: peerId,
        alias: decoded['alias'] as String? ?? 'LAN Peer',
        lastSeen: DateTime.now().millisecondsSinceEpoch,
        transport: PeerTransport.lan,
        address: datagram.address.address,
        port: (decoded['port'] as num?)?.toInt(),
      );
      unawaited(_emitPeerUpdate());
    } on FormatException {
      // Ignore malformed discovery packets from the local network.
    } on SocketException {
      // Ignore transient UDP socket failures and keep discovery alive.
    }
  }

  void _broadcastBeacon() {
    final socket = _discoverySocket;
    if (socket == null || _peerId == null || _alias == null || _tcpPort == null) {
      return;
    }

    final payload = jsonEncode(<String, dynamic>{
      'type': 'LAN_BEACON',
      'peerId': _peerId,
      'alias': _alias,
      'port': _tcpPort,
    });
    final bytes = utf8.encode(payload);
    try {
      socket.send(bytes, _multicastGroup, _discoveryPort);
      socket.send(bytes, InternetAddress('255.255.255.255'), _discoveryPort);
    } on SocketException {
      // Some networks and emulators reject UDP broadcast; keep the app running.
    }
  }

  Future<void> _connectRelay() async {
    if (_relaySocket != null || _peerId == null || _alias == null || _tcpPort == null) {
      return;
    }
    try {
      final socket = await Socket.connect(
        _emulatorRelayHost,
        _relayPort,
        timeout: const Duration(seconds: 2),
      );
      _relaySocket = socket;
      _relaySubscription = socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            _handleRelayLine,
            onError: (_) => _handleRelayDisconnect(),
            onDone: _handleRelayDisconnect,
            cancelOnError: true,
          );
      _sendRelayMessage(<String, dynamic>{
        'type': 'REGISTER',
        'peerId': _peerId,
        'alias': _alias,
        'port': _tcpPort,
      });
    } on SocketException {
      _scheduleRelayReconnect();
    } on TimeoutException {
      _scheduleRelayReconnect();
    }
  }

  void _handleRelayLine(String line) {
    final message = jsonDecode(line) as Map<String, dynamic>;
    final type = message['type'] as String?;
    switch (type) {
      case 'PEER_SNAPSHOT':
        _updateRelayPeers(message['peers'] as List<dynamic>);
      case 'HANDSHAKE_PROXY':
        _replyToHandshakeProxy(message);
      case 'SYNC_PROXY':
        _replyToSyncProxy(message);
      case 'PROXY_RESPONSE':
        final requestId = message['requestId'] as String;
        final completer = _relayPending.remove(requestId);
        if (completer == null || completer.isCompleted) {
          return;
        }
        final error = message['error'] as String?;
        if (error != null) {
          completer.completeError(StateError(error));
          return;
        }
        completer.complete(Map<String, dynamic>.from(message['payload'] as Map));
    }
  }

  void _updateRelayPeers(List<dynamic> rawPeers) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final next = <String, PeerInfo>{};
    for (final item in rawPeers.cast<Map<dynamic, dynamic>>()) {
      final peerId = item['peerId'] as String;
      if (peerId == _peerId) {
        continue;
      }
      next[peerId] = PeerInfo(
        peerId: peerId,
        alias: item['alias'] as String? ?? 'Relay Peer',
        lastSeen: now,
        transport: PeerTransport.relay,
        address: _emulatorRelayHost.address,
        port: _relayPort,
      );
    }
    _relayPeers
      ..clear()
      ..addAll(next);
    unawaited(_emitPeerUpdate());
  }

  Future<void> _replyToHandshakeProxy(Map<String, dynamic> message) async {
    _sendRelayMessage(<String, dynamic>{
      'type': 'PROXY_RESPONSE',
      'requestId': message['requestId'] as String,
      'payload': <String, dynamic>{
        'type': 'HANDSHAKE_ACK',
        'peerId': _peerId,
        'alias': _alias,
        'transport': 'relay',
      },
    });
  }

  Future<void> _replyToSyncProxy(Map<String, dynamic> message) async {
    final handler = _syncHandler;
    if (handler == null) {
      _sendRelayMessage(<String, dynamic>{
        'type': 'PROXY_RESPONSE',
        'requestId': message['requestId'] as String,
        'error': 'No sync handler registered.',
      });
      return;
    }

    try {
      final requestJson = Map<String, dynamic>.from(message['payload'] as Map);
      final response = await handler(
        SyncRequest(
          peerId: requestJson['peerId'] as String,
          since: (requestJson['since'] as num).toInt(),
          lastKnownEventId: requestJson['lastKnownEventId'] as String?,
          offeredEvents: ((requestJson['offeredEvents'] as List<dynamic>? ?? const <dynamic>[])
              .cast<Map<dynamic, dynamic>>()
              .map((item) => MeshEvent.fromEnvelopeJson(Map<String, dynamic>.from(item)))
              .toList()),
        ),
      );
      _sendRelayMessage(<String, dynamic>{
        'type': 'PROXY_RESPONSE',
        'requestId': message['requestId'] as String,
        'payload': response.toJson(),
      });
    } catch (error) {
      _sendRelayMessage(<String, dynamic>{
        'type': 'PROXY_RESPONSE',
        'requestId': message['requestId'] as String,
        'error': error.toString(),
      });
    }
  }

  Future<Map<String, dynamic>> _relayRoundTrip({
    required String type,
    required String targetPeerId,
    required Map<String, dynamic> payload,
  }) async {
    if (_relaySocket == null) {
      throw StateError('Emulator relay is not connected. Start tool/lan_relay.dart on the host.');
    }
    final requestId = '${_peerId ?? 'peer'}-${_requestCounter++}';
    final completer = Completer<Map<String, dynamic>>();
    _relayPending[requestId] = completer;
    _sendRelayMessage(<String, dynamic>{
      'type': type,
      'requestId': requestId,
      'targetPeerId': targetPeerId,
      'payload': payload,
    });
    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        _relayPending.remove(requestId);
        throw TimeoutException('Relay request timed out.');
      },
    );
  }

  void _sendRelayMessage(Map<String, dynamic> message) {
    final socket = _relaySocket;
    if (socket == null) {
      throw StateError('Relay socket not connected.');
    }
    socket.writeln(jsonEncode(message));
  }

  void _handleRelayDisconnect() {
    if (_disposed) {
      return;
    }
    _relayPeers.clear();
    _relaySocket = null;
    final subscription = _relaySubscription;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }
    _relaySubscription = null;
    for (final pending in _relayPending.values) {
      if (!pending.isCompleted) {
        pending.completeError(StateError('Relay disconnected.'));
      }
    }
    _relayPending.clear();
    _scheduleRelayReconnect();
    unawaited(_emitPeerUpdate());
  }

  void _scheduleRelayReconnect() {
    if (!_isEmulator || _relayRetryTimer?.isActive == true) {
      return;
    }
    _relayRetryTimer = Timer(const Duration(seconds: 3), () {
      _relayRetryTimer = null;
      unawaited(_connectRelay());
    });
  }

  Future<void> _acquireMulticastAccess() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _networkChannel.invokeMethod<void>('acquireMulticastLock');
    } on MissingPluginException {
      // Ignore on platforms without an Android host implementation.
    }
  }

  Future<void> _releaseMulticastAccess() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _networkChannel.invokeMethod<void>('releaseMulticastLock');
    } on MissingPluginException {
      // Ignore on platforms without an Android host implementation.
    }
  }

  Future<bool> _detectEmulator() async {
    if (!Platform.isAndroid) {
      return false;
    }
    try {
      return await _networkChannel.invokeMethod<bool>('isEmulator') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _emitPeerUpdate() async {
    final handler = _peerDiscoveryHandler;
    if (handler == null || _disposed) {
      return;
    }
    await handler(discoveredPeers());
  }
}
