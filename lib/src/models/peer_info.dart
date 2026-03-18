enum PeerTransport { bluetooth, lan, relay }

class PeerInfo {
  const PeerInfo({
    required this.peerId,
    required this.alias,
    required this.lastSeen,
    this.isReachable = true,
    this.isConnected = false,
    this.lastSyncAt,
    this.transport = PeerTransport.bluetooth,
    this.address,
    this.port,
  });

  final String peerId;
  final String alias;
  final int lastSeen;
  final bool isReachable;
  final bool isConnected;
  final int? lastSyncAt;
  final PeerTransport transport;
  final String? address;
  final int? port;

  PeerInfo copyWith({
    String? peerId,
    String? alias,
    int? lastSeen,
    bool? isReachable,
    bool? isConnected,
    int? lastSyncAt,
    PeerTransport? transport,
    String? address,
    int? port,
  }) {
    return PeerInfo(
      peerId: peerId ?? this.peerId,
      alias: alias ?? this.alias,
      lastSeen: lastSeen ?? this.lastSeen,
      isReachable: isReachable ?? this.isReachable,
      isConnected: isConnected ?? this.isConnected,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      transport: transport ?? this.transport,
      address: address ?? this.address,
      port: port ?? this.port,
    );
  }

  Map<String, Object?> toDbMap() => <String, Object?>{
        'peerId': peerId,
        'alias': alias,
        'lastSeen': lastSeen,
        'lastSyncAt': lastSyncAt,
        'transport': transport.name,
        'address': address,
        'port': port,
      };
}
