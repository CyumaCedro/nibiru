import 'package:flutter/material.dart';

import '../models/app_state.dart';
import '../models/peer_info.dart';
import '../services/app_controller.dart';
import '../services/glyph_parser.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<void> _showProfileEditor(AppState state) async {
    final identity = state.identity;
    if (identity == null) {
      return;
    }
    final displayNameController = TextEditingController(text: identity.displayName ?? '');
    final aboutController = TextEditingController(text: identity.about ?? '');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Edit profile',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: displayNameController,
                decoration: const InputDecoration(labelText: 'Display name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: aboutController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'About'),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    await widget.controller.updateProfile(
                      displayName: displayNameController.text,
                      about: aboutController.text,
                    );
                    navigator.pop();
                  },
                  child: const Text('Save profile'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showContactsSheet(AppState state) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return _ContactsSheet(
          peers: state.peers,
          onConnect: widget.controller.connectPeer,
          onSync: widget.controller.syncWithPeer,
          onEdit: _showPeerEditor,
          onCreate: _showCreateContactSheet,
        );
      },
    );
  }

  Future<void> _showCreateContactSheet() async {
    final peerIdController = TextEditingController();
    final displayNameController = TextEditingController();
    final noteController = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'New contact',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: peerIdController,
                decoration: const InputDecoration(
                  labelText: 'Peer ID',
                  hintText: 'abc12345',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: displayNameController,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    await widget.controller.createContact(
                      peerId: peerIdController.text,
                      displayName: displayNameController.text,
                      note: noteController.text,
                    );
                    navigator.pop();
                  },
                  child: const Text('Create contact'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showPeerEditor(PeerInfo peer) async {
    final displayNameController = TextEditingController(text: peer.displayName ?? '');
    final noteController = TextEditingController(text: peer.note ?? '');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                peer.alias,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: displayNameController,
                decoration: const InputDecoration(labelText: 'Remember as'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    await widget.controller.updatePeerProfile(
                      peerId: peer.peerId,
                      displayName: displayNameController.text,
                      note: noteController.text,
                    );
                    navigator.pop();
                  },
                  child: const Text('Save contact'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final state = widget.controller.state;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/nibiru.png',
                    width: 28,
                    height: 28,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
                const Text('Nibiru'),
              ],
            ),
            actions: [
              IconButton(
                onPressed: widget.controller.requestPermissions,
                icon: const Icon(Icons.verified_user_outlined),
                tooltip: 'Request permissions',
              ),
              IconButton(
                onPressed: () => _showContactsSheet(state),
                icon: const Icon(Icons.people_alt_outlined),
                tooltip: 'Contacts',
              ),
              IconButton(
                onPressed: state.scanActive ? null : widget.controller.scanPeers,
                icon: const Icon(Icons.radar),
                tooltip: 'Scan peers',
              ),
            ],
          ),
          body: state.loading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      children: [
                        _TopBar(
                          state: state,
                          onEditProfile: () => _showProfileEditor(state),
                        ),
                        if (state.error != null) _ErrorBanner(message: state.error!),
                        const SizedBox(height: 12),
                        Expanded(
                          child: _SectionCard(
                            padding: EdgeInsets.zero,
                            title: 'Chat',
                            expandChild: true,
                            child: Column(
                              children: [
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                                    child: _EventFeed(state: state),
                                  ),
                                ),
                                _Composer(
                                  composer: state.composer,
                                  peers: state.peers,
                                  onChanged: widget.controller.updateComposer,
                                  onSubmit: widget.controller.submitGlyph,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _SectionCard(
                          title: 'Diagnostics',
                          child: _ProjectionView(state: state),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.state,
    required this.onEditProfile,
  });

  final AppState state;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final identity = state.identity;
    if (identity == null) {
      return const SizedBox.shrink();
    }

    final connectedCount = state.peers.where((peer) => peer.isConnected).length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF163832), Color(0xFF2D6A4F)],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: Colors.white24,
            foregroundColor: Colors.white,
              child: Text(
                identity.label.substring(0, 1).toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  identity.label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  identity.about?.trim().isNotEmpty == true
                      ? identity.about!
                      : '$connectedCount connected | ${state.events.length} events',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white70,
                      ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onEditProfile,
            icon: const Icon(Icons.edit_outlined, color: Colors.white),
            tooltip: 'Edit profile',
          ),
          _QuickStat(label: 'Peer ID', value: identity.peerId),
        ],
      ),
    );
  }
}

class _QuickStat extends StatelessWidget {
  const _QuickStat({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white12,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Colors.white70,
                ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return _Banner(
      color: const Color(0xFFF8D7DA),
      icon: Icons.error_outline,
      message: message,
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.color,
    required this.icon,
    required this.message,
  });

  final Color color;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(icon),
              const SizedBox(width: 12),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.expandChild = false,
  });

  final String title;
  final Widget child;
  final EdgeInsets padding;
  final bool expandChild;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x16000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            if (padding != EdgeInsets.zero) ...[
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
            ] else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      ),
                ),
            if (expandChild) Expanded(child: child) else child,
          ],
        ),
      ),
    );
  }
}

class _ContactsSheet extends StatelessWidget {
  const _ContactsSheet({
    required this.peers,
    required this.onConnect,
    required this.onSync,
    required this.onEdit,
    required this.onCreate,
  });

  final List<PeerInfo> peers;
  final ValueChanged<PeerInfo> onConnect;
  final ValueChanged<PeerInfo> onSync;
  final ValueChanged<PeerInfo> onEdit;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    if (peers.isEmpty) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Text('No nearby peers yet. Discovery runs automatically.'),
        ),
      );
    }

    final sortedPeers = [...peers]
      ..sort((a, b) {
        if (a.isConnected != b.isConnected) {
          return a.isConnected ? -1 : 1;
        }
        return b.lastSeen.compareTo(a.lastSeen);
      });

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('New contact'),
              ),
            ),
          ),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: sortedPeers.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final peer = sortedPeers[index];
                return _PeerContactRow(
                  peer: peer,
                  onConnect: onConnect,
                  onSync: onSync,
                  onEdit: onEdit,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PeerContactRow extends StatelessWidget {
  const _PeerContactRow({
    required this.peer,
    required this.onConnect,
    required this.onSync,
    required this.onEdit,
  });

  final PeerInfo peer;
  final ValueChanged<PeerInfo> onConnect;
  final ValueChanged<PeerInfo> onSync;
  final ValueChanged<PeerInfo> onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBF8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFD8E2DC)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor:
                peer.isConnected ? const Color(0xFF163832) : const Color(0xFFE3ECE6),
              foregroundColor: peer.isConnected ? Colors.white : const Color(0xFF163832),
              child: Text(
                peer.label.substring(0, 1).toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  peer.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  peer.note?.trim().isNotEmpty == true
                      ? peer.note!
                      : (peer.isConnected ? 'Connected' : 'Nearby'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF5C6F65),
                      ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => onEdit(peer),
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit contact',
          ),
          TextButton(
            onPressed: () => onConnect(peer),
            child: const Text('Connect'),
          ),
          FilledButton.tonal(
            onPressed: () => onSync(peer),
            child: const Text('Sync'),
          ),
        ],
      ),
    );
  }
}

class _EventFeed extends StatelessWidget {
  const _EventFeed({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final visibleMessages = state.projection.messages.reversed.take(20).toList();
    if (visibleMessages.isEmpty) {
      return const Center(
        child: Text('No messages yet. Send a message or money to start the mesh.'),
      );
    }

    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: visibleMessages.length,
      itemBuilder: (context, index) => _ChatBubble(message: visibleMessages[index]),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final ProjectionMessage message;

  @override
  Widget build(BuildContext context) {
    final bubbleColor =
        message.isSelf ? const Color(0xFF163832) : const Color(0xFFF2F7F3);
    final textColor = message.isSelf ? Colors.white : const Color(0xFF163832);

    return Align(
      alignment: message.isSelf ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: message.hasConflict
                  ? const Color(0xFFC44536)
                  : (message.isSelf
                      ? const Color(0xFF163832)
                      : const Color(0xFFB7D1C3)),
              width: message.hasConflict ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message.authorLabel,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                message.body,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: textColor),
              ),
              const SizedBox(height: 6),
              Text(
                _relativeTime(message.timestamp),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: message.isSelf ? Colors.white70 : const Color(0xFF5C6F65),
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _relativeTime(int timestamp) {
    final deltaMs = DateTime.now().millisecondsSinceEpoch - timestamp;
    final status = message.deliveryLabel == null ? '' : ' | ${message.deliveryLabel}';
    if (deltaMs <= const Duration(seconds: 5).inMilliseconds) {
      if (message.hasConflict) {
        return 'just now$status | conflict';
      }
      return 'just now$status';
    }
    final suffix = message.hasConflict ? '$status | conflict' : status;
    return '${_formatRelativeDuration(deltaMs)} ago$suffix';
  }
}

class _ProjectionView extends StatelessWidget {
  const _ProjectionView({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final projection = state.projection;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      title: const Text('View diagnostics'),
      children: [
        if (projection.conflicts.isNotEmpty) ...[
          Text(
            'Conflicts',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ...projection.conflicts.take(4).map(
            (conflict) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('- ${conflict.message}'),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          'Balances',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: projection.balances.entries
              .map(
                (entry) => Chip(
                  label: Text(
                    '${entry.key.substring(0, entry.key.length > 12 ? 12 : entry.key.length)}: ${entry.value}',
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 16),
        Text(
          'Votes',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (projection.votes.isEmpty) const Text('No votes yet.'),
        ...projection.votes.entries.map((entry) => Text('${entry.key}: ${entry.value}')),
        const SizedBox(height: 16),
        Text(
          'Logs',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (projection.logs.isEmpty) const Text('No logs yet.'),
        ...projection.logs.take(8).map(Text.new),
      ],
    );
  }
}

enum _ComposeMode { message, money }

class _Composer extends StatefulWidget {
  const _Composer({
    required this.composer,
    required this.peers,
    required this.onChanged,
    required this.onSubmit,
  });

  final String composer;
  final List<PeerInfo> peers;
  final ValueChanged<String> onChanged;
  final Future<void> Function() onSubmit;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  late final TextEditingController _advancedController;
  late final TextEditingController _valueController;
  _ComposeMode _mode = _ComposeMode.message;
  String _selectedTarget = 'G';

  @override
  void initState() {
    super.initState();
    _advancedController = TextEditingController(text: widget.composer);
    _valueController = TextEditingController(text: 'hello');
    _syncFromPeers();
  }

  @override
  void didUpdateWidget(covariant _Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_advancedController.text != widget.composer) {
      _advancedController.value = TextEditingValue(
        text: widget.composer,
        selection: TextSelection.collapsed(offset: widget.composer.length),
      );
    }
    _syncFromPeers();
  }

  @override
  void dispose() {
    _advancedController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  void _syncFromPeers() {
    final availableTargets = <String>{
      'G',
      ...widget.peers.map((peer) => peer.peerId),
    };
    if (!availableTargets.contains(_selectedTarget)) {
      _selectedTarget = widget.peers.isNotEmpty ? widget.peers.first.peerId : 'G';
    }
  }

  Future<void> _submitQuickAction() async {
    final targetToken = _selectedTarget == 'G'
        ? '${GlyphParser.groupGlyph}G'
        : '${GlyphParser.userGlyph}$_selectedTarget';
    final rawValue = _valueController.text.trim();
    if (_mode == _ComposeMode.money) {
      widget.onChanged('${GlyphParser.sendGlyph} $targetToken $rawValue');
    } else {
      widget.onChanged('${GlyphParser.messageGlyph} $targetToken $rawValue');
    }
    await widget.onSubmit();
    if (!mounted) {
      return;
    }
    setState(() {
      _valueController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final canSendQuickly = _valueController.text.trim().isNotEmpty;
    final sortedPeers = [...widget.peers]
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFE2E8E2))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<_ComposeMode>(
            segments: const [
              ButtonSegment(
                value: _ComposeMode.message,
                icon: Icon(Icons.chat_bubble_outline),
                label: Text('Message'),
              ),
              ButtonSegment(
                value: _ComposeMode.money,
                icon: Icon(Icons.payments_outlined),
                label: Text('Money'),
              ),
            ],
            selected: <_ComposeMode>{_mode},
            onSelectionChanged: (next) {
              setState(() {
                _mode = next.first;
                _valueController.clear();
              });
            },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _selectedTarget,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              labelText: 'Send to',
            ),
            items: [
              const DropdownMenuItem<String>(
                value: 'G',
                child: Text('Group'),
              ),
              ...sortedPeers.map(
                (peer) => DropdownMenuItem<String>(
                  value: peer.peerId,
                  child: Text(peer.label),
                ),
              ),
            ],
            onChanged: (value) {
              if (value == null) {
                return;
              }
              setState(() {
                _selectedTarget = value;
              });
            },
          ),
          if (_selectedTarget != 'G')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Selected contact: ${sortedPeers.firstWhere((peer) => peer.peerId == _selectedTarget, orElse: () => PeerInfo(peerId: _selectedTarget, alias: _selectedTarget, lastSeen: 0, transport: PeerTransport.relay)).label}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF5C6F65),
                      ),
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _valueController,
                  maxLength: _mode == _ComposeMode.message ? 30 : null,
                  keyboardType:
                      _mode == _ComposeMode.money ? TextInputType.number : TextInputType.text,
                  decoration: InputDecoration(
                    counterText: '',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
                    labelText: _mode == _ComposeMode.money ? 'Amount' : 'Message',
                    hintText: _mode == _ComposeMode.money ? '50' : 'hello',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: canSendQuickly ? _submitQuickAction : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
                ),
                child: Text(_mode == _ComposeMode.money ? 'Pay' : 'Send'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            title: const Text('Advanced command'),
            children: [
              TextField(
                controller: _advancedController,
                onChanged: widget.onChanged,
                decoration: InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
                  labelText: 'Glyph command',
                  hintText: '${GlyphParser.messageGlyph} ${GlyphParser.groupGlyph}G hello',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _formatRelativeDuration(int deltaMs) {
  final seconds = Duration(milliseconds: deltaMs).inSeconds;
  if (seconds < 60) {
    return '${seconds}s';
  }

  final minutes = Duration(milliseconds: deltaMs).inMinutes;
  if (minutes < 60) {
    return '${minutes}m';
  }

  final hours = Duration(milliseconds: deltaMs).inHours;
  if (hours < 24) {
    return '${hours}h';
  }

  final days = Duration(milliseconds: deltaMs).inDays;
  if (days < 7) {
    return '${days}d';
  }

  final weeks = days ~/ 7;
  if (weeks < 52) {
    return '${weeks}w';
  }

  return '${days ~/ 365}y';
}
