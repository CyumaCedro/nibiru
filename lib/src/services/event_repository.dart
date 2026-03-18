import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/mesh_event.dart';
import '../models/peer_info.dart';

class EventRepository {
  Database? _db;

  Future<void> initialize() async {
    _db ??= await openDatabase(
      p.join(await getDatabasesPath(), 'glyphmesh.db'),
      version: 4,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE events(
            id TEXT PRIMARY KEY,
            author TEXT NOT NULL,
            timestamp INTEGER NOT NULL,
            type TEXT NOT NULL,
            payload TEXT NOT NULL,
            parsed TEXT NOT NULL,
            refs TEXT NOT NULL,
            signature TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE peers(
            peerId TEXT PRIMARY KEY,
            alias TEXT NOT NULL,
            lastSeen INTEGER NOT NULL,
            lastSyncAt INTEGER,
            transport TEXT NOT NULL DEFAULT 'bluetooth',
            address TEXT,
            port INTEGER,
            displayName TEXT,
            note TEXT
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE peers ADD COLUMN lastSyncAt INTEGER');
        }
        if (oldVersion < 3) {
          await db.execute(
            "ALTER TABLE peers ADD COLUMN transport TEXT NOT NULL DEFAULT 'bluetooth'",
          );
          await db.execute('ALTER TABLE peers ADD COLUMN address TEXT');
          await db.execute('ALTER TABLE peers ADD COLUMN port INTEGER');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE peers ADD COLUMN displayName TEXT');
          await db.execute('ALTER TABLE peers ADD COLUMN note TEXT');
        }
      },
    );
  }

  Future<List<MeshEvent>> loadEvents() async {
    final rows = await _db!.query('events', orderBy: 'timestamp ASC, id ASC');
    return rows.map(MeshEvent.fromDbMap).toList();
  }

  Future<List<MeshEvent>> loadEventsSince(int since) async {
    final rows = await _db!.query(
      'events',
      where: 'timestamp >= ?',
      whereArgs: [since],
      orderBy: 'timestamp ASC, id ASC',
    );
    return rows.map(MeshEvent.fromDbMap).toList();
  }

  Future<void> appendEvent(MeshEvent event) async {
    await _db!.insert(
      'events',
      event.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> appendEvents(Iterable<MeshEvent> events) async {
    final batch = _db!.batch();
    for (final event in events) {
      batch.insert(
        'events',
        event.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> upsertPeers(Iterable<PeerInfo> peers) async {
    final batch = _db!.batch();
    for (final peer in peers) {
      batch.insert(
        'peers',
        peer.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<PeerInfo>> loadPeers() async {
    final rows = await _db!.query('peers', orderBy: 'lastSeen DESC');
    return rows
        .map(
          (row) => PeerInfo(
            peerId: row['peerId'] as String,
            alias: row['alias'] as String,
            lastSeen: row['lastSeen'] as int,
            lastSyncAt: row['lastSyncAt'] as int?,
            transport: PeerTransport.values.firstWhere(
              (value) => value.name == ((row['transport'] as String?) ?? 'bluetooth'),
            ),
            address: row['address'] as String?,
            port: row['port'] as int?,
            displayName: row['displayName'] as String?,
            note: row['note'] as String?,
          ),
        )
        .toList();
  }
}
