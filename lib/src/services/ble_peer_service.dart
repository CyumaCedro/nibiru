import 'dart:async';

import 'package:flutter/services.dart';

import '../models/mesh_event.dart';
import '../models/peer_info.dart';
import '../models/sync_models.dart';

typedef BleSyncRequestHandler = Future<SyncResponse> Function(SyncRequest request);

class BlePeerService {
  static const MethodChannel _channel = MethodChannel('glyphmesh/ble');

  BleSyncRequestHandler? _syncHandler;

  Future<void> initialize({
    required String peerId,
    required String alias,
    required BleSyncRequestHandler onSyncRequest,
  }) async {
    _syncHandler = onSyncRequest;
    _channel.setMethodCallHandler(_handleNativeCall);
    await _channel.invokeMethod<void>('initializeNode', <String, dynamic>{
      'peerId': peerId,
      'alias': alias,
    });
  }

  Future<List<PeerInfo>> scan() async {
    final result = await _channel.invokeListMethod<dynamic>('scanPeers');
    final now = DateTime.now().millisecondsSinceEpoch;

    if (result == null) {
      return const <PeerInfo>[];
    }

    return result
        .map(
          (item) => PeerInfo(
            peerId: item['peerId'] as String,
            alias: item['alias'] as String,
            lastSeen: (item['lastSeen'] as num?)?.toInt() ?? now,
            transport: PeerTransport.bluetooth,
            address: item['address'] as String?,
          ),
        )
        .toList();
  }

  Future<Map<String, dynamic>> connect(PeerInfo peer) async {
    final result = await _channel.invokeMethod<dynamic>(
      'connectPeer',
      <String, dynamic>{'peerId': peer.peerId},
    );
    return (result as Map<Object?, Object?>).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> sync(PeerInfo peer, SyncRequest request) async {
    final result = await _channel.invokeMethod<dynamic>(
      'syncWithPeer',
      <String, dynamic>{
        'peerId': peer.peerId,
        'request': request.toJson(),
      },
    );
    return (result as Map<Object?, Object?>).cast<String, dynamic>();
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != 'handleBleSyncRequest') {
      throw MissingPluginException('Unknown method ${call.method}');
    }

    final handler = _syncHandler;
    if (handler == null) {
      throw StateError('BLE sync handler not initialized.');
    }

    final args = (call.arguments as Map<Object?, Object?>).cast<String, dynamic>();
    final requestJson = (args['request'] as Map<Object?, Object?>).cast<String, dynamic>();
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
    return response.toJson();
  }
}
