import 'package:convert/convert.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/glyph_models.dart';
import '../models/identity.dart';
import '../models/mesh_event.dart';

class IdentityService {
  static const _publicKeyKey = 'glyphmesh.publicKey';
  static const _privateKeyKey = 'glyphmesh.privateKey';
  static const _aliasKey = 'glyphmesh.alias';

  IdentityService();

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Ed25519 _algorithm = Ed25519();

  Future<Identity> loadOrCreate() async {
    final storedPublic = await _storage.read(key: _publicKeyKey);
    final storedPrivate = await _storage.read(key: _privateKeyKey);
    final storedAlias = await _storage.read(key: _aliasKey);

    if (storedPublic != null && storedPrivate != null) {
      final peerId = (await MeshEvent.computeId(<String, dynamic>{
        'publicKey': storedPublic,
      }))
          .substring(0, 8);
      return Identity(
        publicKey: storedPublic,
        privateKey: storedPrivate,
        alias: storedAlias ?? 'Nomad-$peerId',
        peerId: peerId,
      );
    }

    final keyPair = await _algorithm.newKeyPair();
    final keyPairData = await keyPair.extract();
    final publicKey = hex.encode(keyPairData.publicKey.bytes);
    final privateKey = hex.encode(keyPairData.bytes);
    final peerId = (await MeshEvent.computeId(<String, dynamic>{
      'publicKey': publicKey,
    }))
        .substring(0, 8);
    final alias = 'Nomad-$peerId';

    await _storage.write(key: _publicKeyKey, value: publicKey);
    await _storage.write(key: _privateKeyKey, value: privateKey);
    await _storage.write(key: _aliasKey, value: alias);

    return Identity(
      publicKey: publicKey,
      privateKey: privateKey,
      alias: alias,
      peerId: peerId,
    );
  }

  Future<MeshEvent> createSignedEvent({
    required Identity identity,
    required String payload,
    required ParsedGlyphCommand parsed,
    required List<String> refs,
  }) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final canonical = <String, dynamic>{
      'author': identity.publicKey,
      'timestamp': timestamp,
      'type': MeshEventType.glyphCommand.name,
      'payload': payload,
      'parsed': parsed.toJson(),
      'refs': refs,
    };
    final eventId = await MeshEvent.computeId(canonical);
    final signature = await signEventId(
      eventId: eventId,
      privateKeyHex: identity.privateKey,
      publicKeyHex: identity.publicKey,
    );
    return MeshEvent(
      id: eventId,
      author: identity.publicKey,
      timestamp: timestamp,
      type: MeshEventType.glyphCommand,
      payload: payload,
      parsed: parsed,
      refs: refs,
      signature: signature,
    );
  }

  Future<String> signEventId({
    required String eventId,
    required String privateKeyHex,
    required String publicKeyHex,
  }) async {
    final signature = await _algorithm.sign(
      eventId.codeUnits,
      keyPair: SimpleKeyPairData(
        hex.decode(privateKeyHex),
        type: KeyPairType.ed25519,
        publicKey: SimplePublicKey(
          hex.decode(publicKeyHex),
          type: KeyPairType.ed25519,
        ),
      ),
    );
    return hex.encode(signature.bytes);
  }
}
