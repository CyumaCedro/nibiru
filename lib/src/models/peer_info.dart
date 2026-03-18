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
    this.displayName,
    this.note,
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
  final String? displayName;
  final String? note;

  String get label =>
      (displayName != null && displayName!.trim().isNotEmpty) ? displayName!.trim() : alias;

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
    String? displayName,
    String? note,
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
      displayName: displayName ?? this.displayName,
      note: note ?? this.note,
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
        'displayName': displayName,
        'note': note,
      };
}
