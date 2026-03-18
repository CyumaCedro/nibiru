import 'mesh_event.dart';

class SyncRequest {
  const SyncRequest({
    required this.peerId,
    required this.since,
    required this.lastKnownEventId,
    this.offeredEvents = const <MeshEvent>[],
  });

  final String peerId;
  final int since;
  final String? lastKnownEventId;
  final List<MeshEvent> offeredEvents;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': 'SYNC_REQUEST',
        'peerId': peerId,
        'since': since,
        'lastKnownEventId': lastKnownEventId,
        'offeredEvents': offeredEvents.map((event) => event.toEnvelopeJson()).toList(),
      };
}

class SyncResponse {
  const SyncResponse({
    required this.peerId,
    required this.events,
    required this.generatedAt,
    this.acceptedOfferIds = const <String>[],
  });

  final String peerId;
  final List<MeshEvent> events;
  final int generatedAt;
  final List<String> acceptedOfferIds;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': 'SYNC_RESPONSE',
        'peerId': peerId,
        'generatedAt': generatedAt,
        'events': events.map((event) => event.toEnvelopeJson()).toList(),
        'acceptedOfferIds': acceptedOfferIds,
      };
}
