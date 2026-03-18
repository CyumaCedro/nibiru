import '../models/mesh_event.dart';
import '../models/sync_models.dart';

class SyncService {
  const SyncService();

  SyncRequest buildRequest({
    required String peerId,
    required List<MeshEvent> currentEvents,
    required List<MeshEvent> offeredEvents,
  }) {
    return SyncRequest(
      peerId: peerId,
      since: currentEvents.isEmpty ? 0 : currentEvents.last.timestamp,
      lastKnownEventId: currentEvents.isEmpty ? null : currentEvents.last.id,
      offeredEvents: offeredEvents,
    );
  }

  SyncResponse buildResponse({
    required String peerId,
    required List<MeshEvent> candidateEvents,
    required SyncRequest request,
    required List<String> acceptedOfferIds,
  }) {
    final filtered = candidateEvents
        .where((event) => event.timestamp >= request.since)
        .toList()
      ..sort(_sortEvents);
    return SyncResponse(
      peerId: peerId,
      events: filtered,
      generatedAt: DateTime.now().millisecondsSinceEpoch,
      acceptedOfferIds: acceptedOfferIds,
    );
  }

  List<MeshEvent> mergeEvents({
    required List<MeshEvent> current,
    required List<MeshEvent> incoming,
  }) {
    final merged = <String, MeshEvent>{
      for (final event in current) event.id: event,
    };

    for (final event in incoming) {
      final existing = merged[event.id];
      if (existing == null) {
        merged[event.id] = event;
        continue;
      }

      if (event.timestamp < existing.timestamp) {
        merged[event.id] = event;
      }
    }

    final events = merged.values.toList()..sort(_sortEvents);
    return events;
  }

  int _sortEvents(MeshEvent a, MeshEvent b) {
    final byTimestamp = a.timestamp.compareTo(b.timestamp);
    if (byTimestamp != 0) {
      return byTimestamp;
    }
    return a.id.compareTo(b.id);
  }
}
