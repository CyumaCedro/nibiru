import 'dart:async';
import 'dart:convert';
import 'dart:io';

class PeerConnection {
  PeerConnection({
    required this.peerId,
    required this.alias,
    required this.socket,
  });

  final String peerId;
  String alias;
  final Socket socket;
}

Future<void> main() async {
  final server = await ServerSocket.bind(InternetAddress.anyIPv4, 45455, shared: true);
  final peers = <String, PeerConnection>{};
  final routes = <String, String>{};

  stdout.writeln('GlyphMesh relay listening on ${server.address.address}:45455');

  await for (final socket in server) {
    unawaited(_handleClient(socket, peers, routes));
  }
}

Future<void> _handleClient(
  Socket socket,
  Map<String, PeerConnection> peers,
  Map<String, String> routes,
) async {
  String? registeredPeerId;
  final lines = socket.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter());

  try {
    await for (final line in lines) {
      final message = jsonDecode(line) as Map<String, dynamic>;
      switch (message['type'] as String?) {
        case 'REGISTER':
          registeredPeerId = message['peerId'] as String;
          peers[registeredPeerId] = PeerConnection(
            peerId: registeredPeerId,
            alias: message['alias'] as String? ?? registeredPeerId,
            socket: socket,
          );
          _broadcastSnapshot(peers);
          break;
        case 'HANDSHAKE_PROXY':
        case 'SYNC_PROXY':
          final requestId = message['requestId'] as String;
          final targetPeerId = message['targetPeerId'] as String;
          final sourcePeerId = registeredPeerId ?? message['peerId'] as String? ?? '';
          final target = peers[targetPeerId];
          if (target == null) {
            _writeJson(socket, <String, dynamic>{
              'type': 'PROXY_RESPONSE',
              'requestId': requestId,
              'error': 'Target peer $targetPeerId is not connected to the relay.',
            });
            break;
          }
          routes[requestId] = sourcePeerId;
          _writeJson(target.socket, <String, dynamic>{
            'type': message['type'],
            'requestId': requestId,
            'sourcePeerId': sourcePeerId,
            'payload': message['payload'],
          });
          break;
        case 'PROXY_RESPONSE':
          final requestId = message['requestId'] as String;
          final returnPeerId = routes.remove(requestId);
          if (returnPeerId == null) {
            break;
          }
          final destination = peers[returnPeerId];
          if (destination == null) {
            break;
          }
          _writeJson(destination.socket, message);
          break;
        default:
          break;
      }
    }
  } finally {
    if (registeredPeerId != null) {
      peers.remove(registeredPeerId);
      routes.removeWhere((_, value) => value == registeredPeerId);
      _broadcastSnapshot(peers);
    }
    await socket.close();
  }
}

void _broadcastSnapshot(Map<String, PeerConnection> peers) {
  final snapshot = <String, dynamic>{
    'type': 'PEER_SNAPSHOT',
    'peers': peers.values
        .map(
          (peer) => <String, dynamic>{
            'peerId': peer.peerId,
            'alias': peer.alias,
          },
        )
        .toList(),
  };

  for (final peer in peers.values) {
    _writeJson(peer.socket, snapshot);
  }
}

void _writeJson(Socket socket, Map<String, dynamic> json) {
  socket.writeln(jsonEncode(json));
}
