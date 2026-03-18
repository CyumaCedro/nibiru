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
  static const _displayNameKey = 'glyphmesh.displayName';
  static const _aboutKey = 'glyphmesh.about';

  IdentityService();

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Ed25519 _algorithm = Ed25519();

  Future<Identity> loadOrCreate() async {
    final storedPublic = await _storage.read(key: _publicKeyKey);
    final storedPrivate = await _storage.read(key: _privateKeyKey);
    final storedAlias = await _storage.read(key: _aliasKey);
    final storedDisplayName = await _storage.read(key: _displayNameKey);
    final storedAbout = await _storage.read(key: _aboutKey);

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
        displayName: storedDisplayName,
        about: storedAbout,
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
      displayName: null,
      about: null,
    );
  }

  Future<Identity> updateProfile({
    required Identity identity,
    required String displayName,
    required String about,
  }) async {
    final normalizedDisplayName = displayName.trim();
    final normalizedAbout = about.trim();
    final nextAlias =
        normalizedDisplayName.isEmpty ? 'Nomad-${identity.peerId}' : normalizedDisplayName;

    await _storage.write(key: _aliasKey, value: nextAlias);
    await _storage.write(
      key: _displayNameKey,
      value: normalizedDisplayName.isEmpty ? null : normalizedDisplayName,
    );
    await _storage.write(
      key: _aboutKey,
      value: normalizedAbout.isEmpty ? null : normalizedAbout,
    );

    return identity.copyWith(
      alias: nextAlias,
      displayName: normalizedDisplayName.isEmpty ? null : normalizedDisplayName,
      about: normalizedAbout.isEmpty ? null : normalizedAbout,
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
