import '../models/app_state.dart';
import '../models/glyph_models.dart';
import '../models/mesh_event.dart';
import '../models/peer_info.dart';

class StateReducer {
  MeshProjection project({
    required Iterable<MeshEvent> events,
    required String selfAlias,
    required String selfAuthor,
    required String selfPeerId,
    required Iterable<PeerInfo> peers,
    required Set<String> relayedMessageIds,
    required Set<String> deliveredMessageIds,
  }) {
    final balances = <String, int>{selfAuthor: 1000, 'G': 0};
    final logs = <String>[];
    final votes = <String, String>{};
    final messages = <ProjectionMessage>[];
    final conflicts = <ProjectionConflict>[];
    final logStates = <String, String>{};
    final decisions = <String, String>{};
    final labels = <String, String>{
      selfAuthor: selfAlias,
      selfPeerId: selfAlias,
      for (final peer in peers) peer.peerId: peer.label,
      'G': 'Group',
    };

    for (final event in events) {
      final isSelf = event.author == selfAuthor;
      final isIncoming = event.parsed.target == selfPeerId && !isSelf;
      final authorLabel = _displayName(event.author, labels);
      var hasConflict = false;
      final targetLabel = _displayName(event.parsed.target, labels);

      switch (event.parsed.action) {
        case GlyphAction.send:
          final amount = event.parsed.value ?? 0;
          final sourceKey = event.author;
          final available = balances[sourceKey] ?? 1000;
          if (available < amount) {
            hasConflict = true;
            conflicts.add(
              ProjectionConflict(
                scope: 'balance:$sourceKey',
                message:
                    '$authorLabel tried to send $amount to $targetLabel with only $available available.',
                eventId: event.id,
              ),
            );
            logs.add('BLOCKED SEND $targetLabel $amount');
          } else {
            balances[sourceKey] = available - amount;
            balances.update(
              event.parsed.target,
              (value) => value + amount,
              ifAbsent: () => amount,
            );
            logs.add('SEND $targetLabel $amount');
          }
          messages.add(
            ProjectionMessage(
              id: event.id,
              authorLabel: authorLabel,
              body: hasConflict
                  ? 'attempted to send $amount to $targetLabel, but the balance was too low.'
                  : isIncoming
                      ? 'sent you $amount.'
                      : 'sent $amount to $targetLabel.',
              timestamp: event.timestamp,
              isSelf: isSelf,
              kind: ProjectionMessageKind.transfer,
              hasConflict: hasConflict,
            ),
          );
        case GlyphAction.request:
          logs.add('REQUEST $targetLabel ${event.parsed.value}');
          messages.add(
            ProjectionMessage(
              id: event.id,
              authorLabel: authorLabel,
              body: 'requested ${event.parsed.value ?? 0} from $targetLabel.',
              timestamp: event.timestamp,
              isSelf: isSelf,
              kind: ProjectionMessageKind.request,
            ),
          );
        case GlyphAction.message:
          final text = event.parsed.text ?? '';
          logs.add('MESSAGE $targetLabel $text');
          final deliveryLabel = isSelf
              ? deliveredMessageIds.contains(event.id)
                  ? 'delivered'
                  : relayedMessageIds.contains(event.id)
                      ? 'relayed'
                      : 'local'
              : null;
          messages.add(
            ProjectionMessage(
              id: event.id,
              authorLabel: authorLabel,
              body: isIncoming
                  ? text
                  : event.parsed.targetKind == GlyphTargetKind.group
                      ? 'shared: $text'
                      : 'to $targetLabel: $text',
              timestamp: event.timestamp,
              isSelf: isSelf,
              kind: ProjectionMessageKind.message,
              deliveryLabel: deliveryLabel,
            ),
          );
        case GlyphAction.vote:
          final nextState = event.parsed.state ?? 'UNKNOWN';
          final previous = votes[event.parsed.target];
          if (previous != null && previous != nextState) {
            hasConflict = true;
            conflicts.add(
              ProjectionConflict(
                scope: 'vote:${event.parsed.target}',
                message: 'Vote for $targetLabel changed from $previous to $nextState.',
                eventId: event.id,
              ),
            );
          }
          votes[event.parsed.target] = nextState;
          messages.add(
            ProjectionMessage(
              id: event.id,
              authorLabel: authorLabel,
              body: 'voted $nextState on $targetLabel.',
              timestamp: event.timestamp,
              isSelf: isSelf,
              kind: ProjectionMessageKind.vote,
              hasConflict: hasConflict,
            ),
          );
        case GlyphAction.log:
          final nextState = event.parsed.state ?? 'UNKNOWN';
          final previous = logStates[event.parsed.target];
          if (previous != null && previous != nextState) {
            hasConflict = true;
            conflicts.add(
              ProjectionConflict(
                scope: 'log:${event.parsed.target}',
                message: 'Item $targetLabel was logged as $previous and later as $nextState.',
                eventId: event.id,
              ),
            );
          }
          logStates[event.parsed.target] = nextState;
          logs.add('ITEM $targetLabel $nextState');
          messages.add(
            ProjectionMessage(
              id: event.id,
              authorLabel: authorLabel,
              body: 'logged item $targetLabel as $nextState.',
              timestamp: event.timestamp,
              isSelf: isSelf,
              kind: ProjectionMessageKind.log,
              hasConflict: hasConflict,
            ),
          );
        case GlyphAction.confirm:
          final previous = decisions[event.parsed.target];
          if (previous != null && previous != 'CONFIRM') {
            hasConflict = true;
            conflicts.add(
              ProjectionConflict(
                scope: 'decision:${event.parsed.target}',
                message: 'Decision for $targetLabel flipped from $previous to CONFIRM.',
                eventId: event.id,
              ),
            );
          }
          decisions[event.parsed.target] = 'CONFIRM';
          logs.add('CONFIRM $targetLabel');
          messages.add(
            ProjectionMessage(
              id: event.id,
              authorLabel: authorLabel,
              body: 'confirmed $targetLabel.',
              timestamp: event.timestamp,
              isSelf: isSelf,
              kind: ProjectionMessageKind.decision,
              hasConflict: hasConflict,
            ),
          );
        case GlyphAction.reject:
          final previous = decisions[event.parsed.target];
          if (previous != null && previous != 'REJECT') {
            hasConflict = true;
            conflicts.add(
              ProjectionConflict(
                scope: 'decision:${event.parsed.target}',
                message: 'Decision for $targetLabel flipped from $previous to REJECT.',
                eventId: event.id,
              ),
            );
          }
          decisions[event.parsed.target] = 'REJECT';
          logs.add('REJECT $targetLabel');
          messages.add(
            ProjectionMessage(
              id: event.id,
              authorLabel: authorLabel,
              body: 'rejected $targetLabel.',
              timestamp: event.timestamp,
              isSelf: isSelf,
              kind: ProjectionMessageKind.decision,
              hasConflict: hasConflict,
            ),
          );
      }
    }

    final displayBalances = <String, int>{};
    for (final entry in balances.entries) {
      final label = _displayName(entry.key, labels);
      displayBalances.update(label, (value) => value + entry.value, ifAbsent: () => entry.value);
    }

    final displayVotes = <String, String>{
      for (final entry in votes.entries) _displayName(entry.key, labels): entry.value,
    };

    return MeshProjection(
      balances: displayBalances,
      logs: logs,
      votes: displayVotes,
      messages: messages,
      conflicts: conflicts,
    );
  }

  String _displayName(String id, Map<String, String> labels) {
    final label = labels[id];
    if (label != null && label.isNotEmpty) {
      return label;
    }
    return id.length <= 8 ? id : id.substring(0, 8);
  }
}
