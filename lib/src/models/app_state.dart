import 'identity.dart';
import 'mesh_event.dart';
import 'peer_info.dart';

enum ProjectionMessageKind { transfer, request, vote, log, decision, message }

class ProjectionMessage {
  const ProjectionMessage({
    required this.id,
    required this.authorLabel,
    required this.body,
    required this.timestamp,
    required this.isSelf,
    required this.kind,
    this.hasConflict = false,
    this.deliveryLabel,
  });

  final String id;
  final String authorLabel;
  final String body;
  final int timestamp;
  final bool isSelf;
  final ProjectionMessageKind kind;
  final bool hasConflict;
  final String? deliveryLabel;
}

class ProjectionConflict {
  const ProjectionConflict({
    required this.scope,
    required this.message,
    required this.eventId,
  });

  final String scope;
  final String message;
  final String eventId;
}

class MeshProjection {
  const MeshProjection({
    required this.balances,
    required this.logs,
    required this.votes,
    required this.messages,
    required this.conflicts,
  });

  final Map<String, int> balances;
  final List<String> logs;
  final Map<String, String> votes;
  final List<ProjectionMessage> messages;
  final List<ProjectionConflict> conflicts;
}

class AppState {
  const AppState({
    this.identity,
    this.events = const <MeshEvent>[],
    this.peers = const <PeerInfo>[],
    this.projection = const MeshProjection(
      balances: <String, int>{},
      logs: <String>[],
      votes: <String, String>{},
      messages: <ProjectionMessage>[],
      conflicts: <ProjectionConflict>[],
    ),
    this.scanActive = false,
    this.composer = '\u2709 \u{1F465}G hello',
    this.error,
    this.loading = true,
    this.lastSyncSummary,
  });

  final Identity? identity;
  final List<MeshEvent> events;
  final List<PeerInfo> peers;
  final MeshProjection projection;
  final bool scanActive;
  final String composer;
  final String? error;
  final bool loading;
  final String? lastSyncSummary;

  AppState copyWith({
    Identity? identity,
    List<MeshEvent>? events,
    List<PeerInfo>? peers,
    MeshProjection? projection,
    bool? scanActive,
    String? composer,
    String? error,
    bool clearError = false,
    bool? loading,
    String? lastSyncSummary,
    bool clearLastSyncSummary = false,
  }) {
    return AppState(
      identity: identity ?? this.identity,
      events: events ?? this.events,
      peers: peers ?? this.peers,
      projection: projection ?? this.projection,
      scanActive: scanActive ?? this.scanActive,
      composer: composer ?? this.composer,
      error: clearError ? null : (error ?? this.error),
      loading: loading ?? this.loading,
      lastSyncSummary: clearLastSyncSummary
          ? null
          : (lastSyncSummary ?? this.lastSyncSummary),
    );
  }
}
