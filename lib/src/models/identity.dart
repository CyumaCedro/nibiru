class Identity {
  const Identity({
    required this.publicKey,
    required this.privateKey,
    required this.alias,
    required this.peerId,
    this.displayName,
    this.about,
  });

  final String publicKey;
  final String privateKey;
  final String alias;
  final String peerId;
  final String? displayName;
  final String? about;

  String get label => (displayName != null && displayName!.trim().isNotEmpty) ? displayName!.trim() : alias;

  Identity copyWith({
    String? publicKey,
    String? privateKey,
    String? alias,
    String? peerId,
    String? displayName,
    String? about,
  }) {
    return Identity(
      publicKey: publicKey ?? this.publicKey,
      privateKey: privateKey ?? this.privateKey,
      alias: alias ?? this.alias,
      peerId: peerId ?? this.peerId,
      displayName: displayName ?? this.displayName,
      about: about ?? this.about,
    );
  }
}
