class Identity {
  const Identity({
    required this.publicKey,
    required this.privateKey,
    required this.alias,
    required this.peerId,
  });

  final String publicKey;
  final String privateKey;
  final String alias;
  final String peerId;
}
