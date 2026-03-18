import 'package:flutter/material.dart';

import 'services/app_controller.dart';
import 'services/ble_peer_service.dart';
import 'services/event_repository.dart';
import 'services/identity_service.dart';
import 'services/local_network_service.dart';
import 'services/permission_service.dart';
import 'services/state_reducer.dart';
import 'ui/home_screen.dart';

class GlyphMeshApp extends StatefulWidget {
  const GlyphMeshApp({super.key});

  @override
  State<GlyphMeshApp> createState() => _GlyphMeshAppState();
}

class _GlyphMeshAppState extends State<GlyphMeshApp> {
  late final AppController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AppController(
      identityService: IdentityService(),
      eventRepository: EventRepository(),
      blePeerService: BlePeerService(),
      reducer: StateReducer(),
      permissionService: PermissionService(),
      localNetworkService: LocalNetworkService(),
    );
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GlyphMesh',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B6E4F),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF6F3EB),
      ),
      home: HomeScreen(controller: _controller),
    );
  }
}
