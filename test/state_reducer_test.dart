import 'package:flutter_test/flutter_test.dart';
import 'package:nibiru/src/models/glyph_models.dart';
import 'package:nibiru/src/models/mesh_event.dart';
import 'package:nibiru/src/models/peer_info.dart';
import 'package:nibiru/src/services/state_reducer.dart';

void main() {
  group('StateReducer', () {
    final reducer = StateReducer();
    const selfAlias = 'Nomad-1234';
    const selfAuthor = 'self_public_key_12345678';
    const peerAuthor = 'peer_public_key_87654321';
    const peerId = 'peer-42';

    test('blocks transfers that overspend and emits a conflict message', () {
      final projection = reducer.project(
        events: [
          _event(
            id: 'send-1',
            author: selfAuthor,
            action: GlyphAction.send,
            target: peerId,
            targetKind: GlyphTargetKind.peer,
            value: 1200,
          ),
        ],
        selfAlias: selfAlias,
        selfAuthor: selfAuthor,
        selfPeerId: 'self-peer',
        peers: const [
          PeerInfo(peerId: peerId, alias: 'River', lastSeen: 1),
        ],
        relayedMessageIds: const <String>{},
        deliveredMessageIds: const <String>{},
      );

      expect(projection.balances[selfAlias], 1000);
      expect(projection.balances['River'], isNull);
      expect(projection.conflicts, hasLength(1));
      expect(projection.conflicts.single.message, contains('River'));
      expect(projection.messages.single.hasConflict, isTrue);
    });

    test('tracks conflicting decisions and keeps the latest state', () {
      final projection = reducer.project(
        events: [
          _event(
            id: 'decision-1',
            author: peerAuthor,
            action: GlyphAction.reject,
            target: peerId,
            targetKind: GlyphTargetKind.peer,
            state: 'REJECT',
          ),
          _event(
            id: 'decision-2',
            author: peerAuthor,
            action: GlyphAction.confirm,
            target: peerId,
            targetKind: GlyphTargetKind.peer,
            state: 'CONFIRM',
          ),
        ],
        selfAlias: selfAlias,
        selfAuthor: selfAuthor,
        selfPeerId: 'self-peer',
        peers: const [
          PeerInfo(peerId: peerId, alias: 'River', lastSeen: 1),
        ],
        relayedMessageIds: const <String>{},
        deliveredMessageIds: const <String>{},
      );

      expect(
        projection.conflicts.single.message,
        contains('flipped from REJECT to CONFIRM'),
      );
      expect(projection.logs.last, 'CONFIRM River');
      expect(projection.messages.last.hasConflict, isTrue);
    });

    test('shows incoming money and messages as receipts', () {
      final projection = reducer.project(
        events: [
          _event(
            id: 'incoming-1',
            author: peerAuthor,
            action: GlyphAction.send,
            target: 'self-peer',
            targetKind: GlyphTargetKind.peer,
            value: 50,
          ),
          _event(
            id: 'incoming-2',
            author: peerAuthor,
            action: GlyphAction.message,
            target: 'self-peer',
            targetKind: GlyphTargetKind.peer,
            text: 'ok received',
          ),
        ],
        selfAlias: selfAlias,
        selfAuthor: selfAuthor,
        selfPeerId: 'self-peer',
        peers: const [
          PeerInfo(peerId: 'self-peer', alias: selfAlias, lastSeen: 1),
        ],
        relayedMessageIds: const <String>{},
        deliveredMessageIds: const <String>{},
      );

      expect(projection.balances[selfAlias], 1050);
      expect(projection.messages.first.body, 'sent you 50.');
      expect(projection.messages.last.body, 'ok received');
    });

    test('marks self-authored messages as local relayed or delivered', () {
      final projection = reducer.project(
        events: [
          _event(
            id: 'msg-1',
            author: selfAuthor,
            action: GlyphAction.message,
            target: peerId,
            targetKind: GlyphTargetKind.peer,
            text: 'hello',
          ),
          _event(
            id: 'msg-2',
            author: selfAuthor,
            action: GlyphAction.message,
            target: peerId,
            targetKind: GlyphTargetKind.peer,
            text: 'again',
          ),
          _event(
            id: 'msg-3',
            author: selfAuthor,
            action: GlyphAction.message,
            target: peerId,
            targetKind: GlyphTargetKind.peer,
            text: 'done',
          ),
        ],
        selfAlias: selfAlias,
        selfAuthor: selfAuthor,
        selfPeerId: 'self-peer',
        peers: const [
          PeerInfo(peerId: peerId, alias: 'River', lastSeen: 1),
        ],
        relayedMessageIds: const <String>{'msg-2'},
        deliveredMessageIds: const <String>{'msg-3'},
      );

      expect(projection.messages[0].deliveryLabel, 'local');
      expect(projection.messages[1].deliveryLabel, 'relayed');
      expect(projection.messages[2].deliveryLabel, 'delivered');
    });
  });
}

MeshEvent _event({
  required String id,
  required String author,
  required GlyphAction action,
  required String target,
  GlyphTargetKind targetKind = GlyphTargetKind.peer,
  int? value,
  String? state,
  String? text,
}) {
  return MeshEvent(
    id: id,
    author: author,
    timestamp: 1,
    type: MeshEventType.glyphCommand,
    payload: '$action $target',
    parsed: ParsedGlyphCommand(
      action: action,
      target: target,
      targetKind: targetKind,
      value: value,
      state: state,
      text: text,
    ),
    refs: const [],
    signature: 'sig',
  );
}
