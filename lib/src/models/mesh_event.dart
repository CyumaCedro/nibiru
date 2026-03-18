import 'dart:convert';

import 'package:convert/convert.dart';
import 'package:cryptography/cryptography.dart';

import 'glyph_models.dart';

enum MeshEventType { glyphCommand }

class MeshEvent {
  const MeshEvent({
    required this.id,
    required this.author,
    required this.timestamp,
    required this.type,
    required this.payload,
    required this.parsed,
    required this.refs,
    required this.signature,
  });

  final String id;
  final String author;
  final int timestamp;
  final MeshEventType type;
  final String payload;
  final ParsedGlyphCommand parsed;
  final List<String> refs;
  final String signature;

  Map<String, dynamic> toCanonicalJson() => <String, dynamic>{
        'author': author,
        'timestamp': timestamp,
        'type': type.name,
        'payload': payload,
        'parsed': parsed.toJson(),
        'refs': refs,
      };

  Map<String, Object?> toDbMap() => <String, Object?>{
        'id': id,
        'author': author,
        'timestamp': timestamp,
        'type': type.name,
        'payload': payload,
        'parsed': jsonEncode(parsed.toJson()),
        'refs': jsonEncode(refs),
        'signature': signature,
      };

  Map<String, dynamic> toEnvelopeJson() => <String, dynamic>{
        'id': id,
        'author': author,
        'timestamp': timestamp,
        'type': type.name,
        'payload': payload,
        'parsed': parsed.toJson(),
        'refs': refs,
        'signature': signature,
      };

  factory MeshEvent.fromDbMap(Map<String, Object?> map) {
    return MeshEvent(
      id: map['id'] as String,
      author: map['author'] as String,
      timestamp: map['timestamp'] as int,
      type: MeshEventType.values.firstWhere(
        (value) => value.name == map['type'] as String,
      ),
      payload: map['payload'] as String,
      parsed: ParsedGlyphCommand.fromJson(
        jsonDecode(map['parsed'] as String) as Map<String, dynamic>,
      ),
      refs: (jsonDecode(map['refs'] as String) as List<dynamic>).cast<String>(),
      signature: map['signature'] as String,
    );
  }

  factory MeshEvent.fromEnvelopeJson(Map<String, dynamic> map) {
    return MeshEvent(
      id: map['id'] as String,
      author: map['author'] as String,
      timestamp: map['timestamp'] as int,
      type: MeshEventType.values.firstWhere(
        (value) => value.name == map['type'] as String,
      ),
      payload: map['payload'] as String,
      parsed: ParsedGlyphCommand.fromJson(map['parsed'] as Map<String, dynamic>),
      refs: (map['refs'] as List<dynamic>).cast<String>(),
      signature: map['signature'] as String,
    );
  }

  static Future<String> computeId(Map<String, dynamic> canonicalJson) async {
    final digest = await Sha256().hash(utf8.encode(jsonEncode(canonicalJson)));
    return hex.encode(digest.bytes);
  }

  Future<bool> verifySignature() async {
    final canonicalId = await computeId(toCanonicalJson());
    if (canonicalId != id) {
      return false;
    }
    final algorithm = Ed25519();
    return algorithm.verify(
      id.codeUnits,
      signature: Signature(
        hex.decode(signature),
        publicKey: SimplePublicKey(
          hex.decode(author),
          type: KeyPairType.ed25519,
        ),
      ),
    );
  }
}
