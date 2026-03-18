import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_state.dart';
import '../models/glyph_models.dart';
import '../models/identity.dart';
import '../models/mesh_event.dart';
import '../models/peer_info.dart';
import '../models/sync_models.dart';
import 'ble_peer_service.dart';
import 'event_repository.dart';
import 'glyph_parser.dart';
import 'identity_service.dart';
import 'local_network_service.dart';
import 'permission_service.dart';
import 'state_reducer.dart';
import 'sync_service.dart';

class AppController extends ChangeNotifier {
  static const int _relayBufferLimit = 20;
  static const int _maxAutoConnections = 10;
  static const Duration _autoMeshInterval = Duration(seconds: 4);

  AppController({
    required IdentityService identityService,
    required EventRepository eventRepository,
    required BlePeerService blePeerService,
    required StateReducer reducer,
    required PermissionService permissionService,
    required LocalNetworkService localNetworkService,
  })  : _identityService = identityService,
        _eventRepository = eventRepository,
        _blePeerService = blePeerService,
        _reducer = reducer,
        _permissionService = permissionService,
        _localNetworkService = localNetworkService;

  final IdentityService _identityService;
  final EventRepository _eventRepository;
  final BlePeerService _blePeerService;
  final StateReducer _reducer;
  final PermissionService _permissionService;
  final LocalNetworkService _localNetworkService;
  final GlyphParser _parser = GlyphParser();
  final SyncService _syncService = const SyncService();
  final List<MeshEvent> _relayBuffer = <MeshEvent>[];
  final Set<String> _relayedMessageIds = <String>{};
  final Set<String> _deliveredMessageIds = <String>{};
  final Set<String> _connectingPeerIds = <String>{};
  final Set<String> _syncingPeerIds = <String>{};
  Timer? _autoMeshTimer;
  bool _autoMeshRunning = false;
  bool _scanRunning = false;

  AppState _state = const AppState();
  AppState get state => _state;

  Future<void> initialize() async {
    try {
      await _eventRepository.initialize();
      final identity = await _identityService.loadOrCreate();
      final events = await _eventRepository.loadEvents();
      final peers = await _eventRepository.loadPeers();
      final permissionsGranted = await _permissionService.ensureTransportPermissions();

      await _blePeerService.initialize(
        peerId: identity.peerId,
        alias: identity.alias,
        onSyncRequest: _handleIncomingSyncRequest,
      );
      await _localNetworkService.initialize(
        peerId: identity.peerId,
        alias: identity.alias,
        onSyncRequest: _handleIncomingSyncRequest,
        onPeersChanged: _handleDiscoveredPeers,
      );

      _state = _state.copyWith(
        identity: identity,
        events: events,
        peers: peers,
        projection: _reducer.project(
          events: events,
          selfAlias: identity.label,
          selfAuthor: identity.publicKey,
          selfPeerId: identity.peerId,
          peers: peers,
          relayedMessageIds: _relayedMessageIds,
          deliveredMessageIds: _deliveredMessageIds,
        ),
        composer: _defaultComposer(peers: peers),
        loading: false,
        clearError: true,
        clearLastSyncSummary: true,
        lastSyncSummary:
            permissionsGranted ? 'Transport permissions granted.' : 'Some transport permissions were denied.',
      );
      notifyListeners();
      _startAutoMesh();
    } catch (error) {
      _state = _state.copyWith(loading: false, error: error.toString());
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _autoMeshTimer?.cancel();
    _localNetworkService.dispose();
    super.dispose();
  }

  void updateComposer(String value) {
    _state = _state.copyWith(
      composer: value,
      clearError: true,
      clearLastSyncSummary: true,
    );
    notifyListeners();
  }

  Future<void> requestPermissions() async {
    final granted = await _permissionService.ensureTransportPermissions();
    _state = _state.copyWith(
      lastSyncSummary:
          granted ? 'Runtime permissions granted for Bluetooth and LAN transport.' : 'Permissions still missing.',
      clearError: true,
    );
    notifyListeners();
  }

  Future<void> updateProfile({
    required String displayName,
    required String about,
  }) async {
    final identity = _requireIdentity();
    try {
      final updatedIdentity = await _identityService.updateProfile(
        identity: identity,
        displayName: displayName,
        about: about,
      );
      _state = _state.copyWith(
        identity: updatedIdentity,
        projection: _reducer.project(
          events: _state.events,
          selfAlias: updatedIdentity.label,
          selfAuthor: updatedIdentity.publicKey,
          selfPeerId: updatedIdentity.peerId,
          peers: _state.peers,
          relayedMessageIds: _relayedMessageIds,
          deliveredMessageIds: _deliveredMessageIds,
        ),
        clearError: true,
      );
      notifyListeners();
    } catch (error) {
      _state = _state.copyWith(error: 'Profile update failed: $error');
      notifyListeners();
    }
  }

  Future<void> updatePeerProfile({
    required String peerId,
    required String displayName,
    required String note,
  }) async {
    final identity = _requireIdentity();
    try {
      final peers = _state.peers
          .map(
            (peer) => peer.peerId == peerId
                ? peer.copyWith(
                    displayName: displayName.trim().isEmpty ? null : displayName.trim(),
                    note: note.trim().isEmpty ? null : note.trim(),
                  )
                : peer,
          )
          .toList(growable: false);
      await _eventRepository.upsertPeers(peers);
      _state = _state.copyWith(
        peers: peers,
        projection: _reducer.project(
          events: _state.events,
          selfAlias: identity.label,
          selfAuthor: identity.publicKey,
          selfPeerId: identity.peerId,
          peers: peers,
          relayedMessageIds: _relayedMessageIds,
          deliveredMessageIds: _deliveredMessageIds,
        ),
        clearError: true,
      );
      notifyListeners();
    } catch (error) {
      _state = _state.copyWith(error: 'Peer profile update failed: $error');
      notifyListeners();
    }
  }

  Future<void> createContact({
    required String peerId,
    required String displayName,
    required String note,
  }) async {
    final identity = _requireIdentity();
    final normalizedPeerId = peerId.trim();
    if (normalizedPeerId.isEmpty) {
      _state = _state.copyWith(error: 'Peer ID is required.');
      notifyListeners();
      return;
    }

    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final existing = _state.peers.where((peer) => peer.peerId == normalizedPeerId).toList();
      final alias = displayName.trim().isEmpty ? 'Contact-$normalizedPeerId' : displayName.trim();
      final newContact = (existing.isNotEmpty ? existing.first : null)?.copyWith(
            alias: alias,
            displayName: displayName.trim().isEmpty ? null : displayName.trim(),
            note: note.trim().isEmpty ? null : note.trim(),
            transport: existing.isNotEmpty ? existing.first.transport : PeerTransport.relay,
            lastSeen: existing.isNotEmpty ? existing.first.lastSeen : now,
          ) ??
          PeerInfo(
            peerId: normalizedPeerId,
            alias: alias,
            lastSeen: now,
            transport: PeerTransport.relay,
            displayName: displayName.trim().isEmpty ? null : displayName.trim(),
            note: note.trim().isEmpty ? null : note.trim(),
          );

      final peers = _mergePeerLists([newContact], _state.peers);
      await _eventRepository.upsertPeers(peers);
      _state = _state.copyWith(
        peers: peers,
        projection: _reducer.project(
          events: _state.events,
          selfAlias: identity.label,
          selfAuthor: identity.publicKey,
          selfPeerId: identity.peerId,
          peers: peers,
          relayedMessageIds: _relayedMessageIds,
          deliveredMessageIds: _deliveredMessageIds,
        ),
        composer: _defaultComposer(peers: peers),
        clearError: true,
      );
      notifyListeners();
    } catch (error) {
      _state = _state.copyWith(error: 'Create contact failed: $error');
      notifyListeners();
    }
  }

  Future<void> scanPeers() async {
    if (_scanRunning) {
      return;
    }
    try {
      _scanRunning = true;
      _state = _state.copyWith(
        scanActive: true,
        clearError: true,
        clearLastSyncSummary: true,
      );
      notifyListeners();

      final blePeers = await _blePeerService.scan();
      final lanPeers = _localNetworkService.discoveredPeers();
      final merged = _mergePeerLists([...blePeers, ...lanPeers], _state.peers);
      await _eventRepository.upsertPeers(merged);

      _state = _state.copyWith(
        peers: merged,
        scanActive: false,
        lastSyncSummary:
            'Discovery complete: ${blePeers.length} Bluetooth peer(s), ${lanPeers.length} LAN peer(s).',
        composer: _defaultComposer(peers: merged),
      );
      notifyListeners();
      unawaited(_reconcileAutoMesh());
    } catch (error) {
      _state = _state.copyWith(
        scanActive: false,
        error: 'Peer scan failed: $error',
      );
      notifyListeners();
    } finally {
      _scanRunning = false;
    }
  }

  Future<void> connectPeer(PeerInfo peer) async {
    if (_connectingPeerIds.contains(peer.peerId)) {
      return;
    }
    _connectingPeerIds.add(peer.peerId);
    try {
      if (peer.transport == PeerTransport.bluetooth) {
        final ack = await _blePeerService.connect(peer);
        _markPeerConnected(peer.peerId);
        _state = _state.copyWith(
          lastSyncSummary:
              'Bluetooth handshake with ${ack['alias'] ?? peer.alias} complete.',
          clearError: true,
        );
      } else {
        await _localNetworkService.handshake(peer);
        _markPeerConnected(peer.peerId);
        _state = _state.copyWith(
          lastSyncSummary: 'LAN handshake with ${peer.alias} complete.',
          clearError: true,
        );
      }
      notifyListeners();
    } catch (error) {
      _state = _state.copyWith(error: 'Connect failed: $error');
      notifyListeners();
    } finally {
      _connectingPeerIds.remove(peer.peerId);
    }
  }

  Future<void> submitGlyph() async {
    final identity = _requireIdentity();
    try {
      final payload = _state.composer.trim();
      final parsed = _parser.parse(payload);
      final refs = _state.events.isEmpty ? <String>[] : <String>[_state.events.last.id];
      final event = await _identityService.createSignedEvent(
        identity: identity,
        payload: payload,
        parsed: parsed,
        refs: refs,
      );

      await _eventRepository.appendEvent(event);
      _enqueueRelayCandidate(event);
      final events = <MeshEvent>[..._state.events, event]..sort(_sortEvents);
      _state = _state.copyWith(
        events: events,
        projection: _reducer.project(
          events: events,
          selfAlias: identity.label,
          selfAuthor: identity.publicKey,
          selfPeerId: identity.peerId,
          peers: _state.peers,
          relayedMessageIds: _relayedMessageIds,
          deliveredMessageIds: _deliveredMessageIds,
        ),
        composer: _defaultComposer(peers: _state.peers),
        clearError: true,
        clearLastSyncSummary: true,
      );
      notifyListeners();
      unawaited(_syncConnectedPeers());
    } catch (error) {
      _state = _state.copyWith(error: error.toString());
      notifyListeners();
    }
  }

  Future<void> syncWithPeer(PeerInfo peer) async {
    if (_syncingPeerIds.contains(peer.peerId)) {
      return;
    }
    _syncingPeerIds.add(peer.peerId);
    final identity = _requireIdentity();
    try {
      final request = _syncService.buildRequest(
        peerId: identity.peerId,
        currentEvents: _state.events,
        offeredEvents: _buildRelayOffer(peer.peerId),
      );

      final responseJson = peer.transport == PeerTransport.bluetooth
          ? await _blePeerService.sync(peer, request)
          : await _localNetworkService.sync(peer, request);
      final response = _parseSyncResponse(responseJson);

      final verified = <MeshEvent>[];
      for (final event in response.events) {
        if (await event.verifySignature()) {
          verified.add(event);
        }
      }

      for (final event in verified) {
        _enqueueRelayCandidate(event);
      }

      _recordOfferObservations(
        peer: peer,
        acceptedOfferIds: response.acceptedOfferIds,
      );

      final merged = _syncService.mergeEvents(current: _state.events, incoming: verified);
      await _eventRepository.appendEvents(verified);
      final syncedAt = DateTime.now().millisecondsSinceEpoch;
      final peers = _state.peers
          .map(
            (item) => item.peerId == peer.peerId
                ? item.copyWith(
                    isConnected: true,
                    lastSeen: syncedAt,
                    lastSyncAt: syncedAt,
                  )
                : item,
          )
          .toList();
      await _eventRepository.upsertPeers(peers);

      _state = _state.copyWith(
        peers: peers,
        events: merged,
        projection: _reducer.project(
          events: merged,
          selfAlias: identity.label,
          selfAuthor: identity.publicKey,
          selfPeerId: identity.peerId,
          peers: peers,
          relayedMessageIds: _relayedMessageIds,
          deliveredMessageIds: _deliveredMessageIds,
        ),
        lastSyncSummary:
            'SYNC_RESPONSE from ${peer.alias}: accepted ${verified.length} event(s) over ${peer.transport.name}.',
        clearError: true,
      );
      notifyListeners();
    } catch (error) {
      _state = _state.copyWith(error: 'Peer sync failed: $error');
      notifyListeners();
    } finally {
      _syncingPeerIds.remove(peer.peerId);
    }
  }

  Future<void> _handleDiscoveredPeers(List<PeerInfo> discovered) async {
    final identity = _state.identity;
    if (identity == null) {
      return;
    }

    final merged = _mergePeerLists(discovered, _state.peers);
    if (_samePeers(merged, _state.peers)) {
      return;
    }

    await _eventRepository.upsertPeers(merged);
    _state = _state.copyWith(
      peers: merged,
        projection: _reducer.project(
          events: _state.events,
        selfAlias: identity.label,
        selfAuthor: identity.publicKey,
        selfPeerId: identity.peerId,
        peers: merged,
        relayedMessageIds: _relayedMessageIds,
        deliveredMessageIds: _deliveredMessageIds,
      ),
      composer: _defaultComposer(peers: merged),
      clearError: true,
    );
    notifyListeners();
    unawaited(_reconcileAutoMesh());
  }

  Future<SyncResponse> _handleIncomingSyncRequest(SyncRequest request) async {
    final identity = _requireIdentity();
    final acceptedOfferIds = <String>[];
    final acceptedEvents = <MeshEvent>[];
    for (final event in request.offeredEvents) {
      if (!await event.verifySignature()) {
        continue;
      }
      acceptedOfferIds.add(event.id);
      acceptedEvents.add(event);
      _enqueueRelayCandidate(event);
    }

    if (acceptedEvents.isNotEmpty) {
      await _eventRepository.appendEvents(acceptedEvents);
      final merged = _syncService.mergeEvents(current: _state.events, incoming: acceptedEvents);
      _state = _state.copyWith(
        events: merged,
        projection: _reducer.project(
          events: merged,
          selfAlias: identity.label,
          selfAuthor: identity.publicKey,
          selfPeerId: identity.peerId,
          peers: _state.peers,
          relayedMessageIds: _relayedMessageIds,
          deliveredMessageIds: _deliveredMessageIds,
        ),
        clearError: true,
      );
      notifyListeners();
    }

    final events = await _eventRepository.loadEventsSince(request.since);
    return _syncService.buildResponse(
      peerId: identity.peerId,
      candidateEvents: events,
      request: request,
      acceptedOfferIds: acceptedOfferIds,
    );
  }

  SyncResponse _parseSyncResponse(Map<String, dynamic> json) {
    final rawEvents = (json['events'] as List<dynamic>)
        .cast<Map<dynamic, dynamic>>()
        .map((item) => MeshEvent.fromEnvelopeJson(Map<String, dynamic>.from(item)))
        .toList();
    return SyncResponse(
      peerId: json['peerId'] as String,
      events: rawEvents,
      generatedAt: (json['generatedAt'] as num).toInt(),
      acceptedOfferIds:
          ((json['acceptedOfferIds'] as List<dynamic>? ?? const <dynamic>[]).cast<String>()),
    );
  }

  List<PeerInfo> _mergePeerLists(List<PeerInfo> discovered, List<PeerInfo> existing) {
    final byId = <String, PeerInfo>{
      for (final peer in existing) peer.peerId: peer,
    };
    for (final peer in discovered) {
      final previous = byId[peer.peerId];
      byId[peer.peerId] = peer.copyWith(
        isConnected: previous?.isConnected ?? false,
        lastSyncAt: previous?.lastSyncAt,
        displayName: previous?.displayName,
        note: previous?.note,
        transport: previous?.transport == PeerTransport.relay &&
                peer.transport != PeerTransport.relay
            ? peer.transport
            : (previous?.transport ?? peer.transport),
      );
    }
    final peers = byId.values.toList()..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));
    return peers;
  }

  void _markPeerConnected(String peerId) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final peers = _state.peers
        .map(
          (item) => item.peerId == peerId
              ? item.copyWith(isConnected: true, lastSeen: now)
              : item,
        )
        .toList();
    _state = _state.copyWith(peers: peers, clearError: true);
  }

  Identity _requireIdentity() {
    final identity = _state.identity;
    if (identity == null) {
      throw StateError('Identity not initialized.');
    }
    return identity;
  }

  int _sortEvents(MeshEvent a, MeshEvent b) {
    final byTimestamp = a.timestamp.compareTo(b.timestamp);
    if (byTimestamp != 0) {
      return byTimestamp;
    }
    return a.id.compareTo(b.id);
  }

  bool _samePeers(List<PeerInfo> a, List<PeerInfo> b) {
    if (identical(a, b)) {
      return true;
    }
    if (a.length != b.length) {
      return false;
    }
    for (var index = 0; index < a.length; index++) {
      final left = a[index];
      final right = b[index];
      if (left.peerId != right.peerId ||
          left.alias != right.alias ||
          left.lastSeen != right.lastSeen ||
          left.lastSyncAt != right.lastSyncAt ||
          left.isConnected != right.isConnected ||
          left.transport != right.transport ||
          left.address != right.address ||
          left.port != right.port) {
        return false;
      }
    }
    return true;
  }

  String _defaultComposer({required List<PeerInfo> peers}) {
    final target = peers.isNotEmpty
        ? '${GlyphParser.userGlyph}${peers.first.peerId}'
        : '${GlyphParser.groupGlyph}G';
    return '${GlyphParser.messageGlyph} $target hello';
  }

  List<MeshEvent> _buildRelayOffer(String syncingPeerId) {
    return _relayBuffer
        .where((event) => event.parsed.target != syncingPeerId || !_deliveredMessageIds.contains(event.id))
        .toList(growable: false);
  }

  void _enqueueRelayCandidate(MeshEvent event) {
    if (event.parsed.action != GlyphAction.message) {
      return;
    }
    if (_relayBuffer.any((item) => item.id == event.id)) {
      return;
    }
    if (_deliveredMessageIds.contains(event.id)) {
      return;
    }
    _relayBuffer.add(event);
    if (_relayBuffer.length > _relayBufferLimit) {
      _relayBuffer.removeRange(0, _relayBuffer.length - _relayBufferLimit);
    }
  }

  void _recordOfferObservations({
    required PeerInfo peer,
    required List<String> acceptedOfferIds,
  }) {
    if (acceptedOfferIds.isEmpty) {
      return;
    }
    final offeredById = <String, MeshEvent>{
      for (final event in _relayBuffer) event.id: event,
      for (final event in _state.events) event.id: event,
    };
    for (final id in acceptedOfferIds) {
      final event = offeredById[id];
      if (event == null || event.parsed.action != GlyphAction.message) {
        continue;
      }
      if (event.parsed.target == peer.peerId) {
        _deliveredMessageIds.add(id);
        _relayedMessageIds.remove(id);
        _relayBuffer.removeWhere((item) => item.id == id);
      } else {
        _relayedMessageIds.add(id);
      }
    }
  }

  void _startAutoMesh() {
    _autoMeshTimer?.cancel();
    _autoMeshTimer = Timer.periodic(_autoMeshInterval, (_) {
      unawaited(_reconcileAutoMesh());
    });
    unawaited(_reconcileAutoMesh());
  }

  Future<void> _reconcileAutoMesh() async {
    if (_autoMeshRunning || _state.loading) {
      return;
    }
    _autoMeshRunning = true;
    try {
      await scanPeers();
      await _autoConnectPeers();
      await _syncConnectedPeers();
    } finally {
      _autoMeshRunning = false;
    }
  }

  Future<void> _autoConnectPeers() async {
    final connectedCount = _state.peers.where((peer) => peer.isConnected).length;
    if (connectedCount >= _maxAutoConnections) {
      return;
    }

    final connectable = _state.peers
        .where((peer) => !peer.isConnected && !_connectingPeerIds.contains(peer.peerId))
        .take(_maxAutoConnections - connectedCount)
        .toList(growable: false);

    for (final peer in connectable) {
      await connectPeer(peer);
    }
  }

  Future<void> _syncConnectedPeers() async {
    final connectedPeers = _state.peers
        .where((peer) => peer.isConnected)
        .take(_maxAutoConnections)
        .toList(growable: false);
    for (final peer in connectedPeers) {
      await syncWithPeer(peer);
    }
  }
}
