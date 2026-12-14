import 'package:coairence/data/models/exercise_session.dart';
import 'package:coairence/data/models/result.dart';
import 'package:coairence/data/repositories/safe_execution.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Schema version of the local profile database.
enum ProfileSchemaVersion {
  /// Draft schema, which stored `patternName` before pattern IDs existed.
  legacy(1),

  /// Current schema: sessions store a stable `patternId`.
  patternId(2);

  const ProfileSchemaVersion(this.number);

  /// Integer stored in SQLite's `PRAGMA user_version`.
  final int number;

  /// The version a freshly created database is written at.
  static const ProfileSchemaVersion current = patternId;
}

class ProfileRepository {
  ProfileRepository({
    DatabaseFactory? databaseFactory,
    this._databasePath,
  }) : _databaseFactory = databaseFactory ?? _defaultDatabaseFactory;

  /// Global sqflite factory, used when no [DatabaseFactory] is injected.
  ///
  /// Wrapped in a getter because the `databaseFactory` parameter above would
  /// otherwise shadow the top-level `databaseFactory` in the initializer list.
  static DatabaseFactory get _defaultDatabaseFactory => databaseFactory;

  /// Set to true during development to simulate slow DB/network.
  // ignore: no_literal_bool_comparisons
  static const bool _simulateSlowLoad = kDebugMode && true;

  final DatabaseFactory _databaseFactory;
  final String? _databasePath;

  Database? _database;

  Future<Database> get database async {
    final database = switch (_database) {
      final Database database => database,
      null => await _initDatabase(),
    };

    _database = database;
    return database;
  }

  Future<Database> _initDatabase() async {
    final path =
        _databasePath ??
        p.join(await _databaseFactory.getDatabasesPath(), 'profile.db');

    return _databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: ProfileSchemaVersion.current.number,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
        onDowngrade: _onDowngrade,
      ),
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patternId TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        durationSeconds INTEGER NOT NULL,
        cyclesCompleted INTEGER NOT NULL,
        localHour INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_sessions_timestamp ON sessions (timestamp)',
    );
    await db.execute(
      'CREATE INDEX idx_sessions_pattern_id ON sessions (patternId)',
    );

    await db.execute('''
      CREATE TABLE stats (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        longestStreak INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE unlocked_achievements (
        achievementId TEXT PRIMARY KEY,
        unlockedAt TEXT NOT NULL
      )
    ''');

    // Seed singleton stats row
    await db.insert(
      'stats',
      {'id': 1, 'longestStreak': 0},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// Brings a pre-release database to the current schema.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    debugPrint(
      '[ProfileDb] upgrading $oldVersion -> $newVersion: resetting local data',
    );
    await _resetSchema(db);
  }

  Future<void> _onDowngrade(Database db, int oldVersion, int newVersion) async {
    debugPrint(
      '[ProfileDb] downgrading $oldVersion -> $newVersion: resetting local data',
    );
    await _resetSchema(db);
  }

  Future<void> _resetSchema(Database db) async {
    await db.execute('DROP TABLE IF EXISTS sessions');
    await db.execute('DROP TABLE IF EXISTS stats');
    await db.execute('DROP TABLE IF EXISTS unlocked_achievements');
    await _onCreate(db, ProfileSchemaVersion.current.number);
  }

  // ---------------------------------------------------------------------------
  // Sessions
  // ---------------------------------------------------------------------------

  Future<void> insertSession(ExerciseSession session) async {
    final db = await database;
    await db.insert('sessions', session.toMap());
  }

  Future<Result<List<ExerciseSession>>> getRecentSessions({
    int limit = 50,
  }) async {
    return SafeExecution.safe(() async {
      if (_simulateSlowLoad) {
        await Future<Null>.delayed(const Duration(seconds: 1));
      }
      final db = await database;
      final maps = await db.rawQuery(
        'SELECT * FROM sessions ORDER BY timestamp DESC LIMIT ?',
        [limit],
      );
      return maps.map(ExerciseSession.fromMap).toList();
    });
  }

  /// Returns all metrics needed by the achievement evaluation layer in a single query.
  /// Keys match the SQL aliases consumed by the achievement evaluation layer.
  Future<Result<Map<String, dynamic>>> getAggregateStats() async {
    return SafeExecution.safe(() async {
      final db = await database;
      final result = await db.rawQuery('''
      SELECT
        COUNT(*) AS totalSessions,
        COALESCE(SUM(durationSeconds), 0) AS totalDurationSeconds,
        COALESCE(SUM(cyclesCompleted), 0) AS totalCycles,
        COALESCE(SUM(CASE WHEN localHour BETWEEN 5 AND 8 THEN 1 ELSE 0 END), 0) AS morningSessions,
        COUNT(DISTINCT strftime('%Y-W%W', timestamp)) AS distinctWeeks,
        COUNT(DISTINCT patternId) AS distinctPatterns
      FROM sessions
    ''');

      return result.first;
    });
  }

  Future<List<DateTime>> getDistinctDates({int limit = 365}) async {
    final db = await database;
    final maps = await db.rawQuery(
      '''
      SELECT DISTINCT DATE(timestamp) AS dateStr
      FROM sessions
      ORDER BY dateStr DESC
      LIMIT ?
      ''',
      [limit],
    );

    return maps
        .map((m) => DateTime.parse('${m['dateStr']!}T00:00:00Z'))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Stats
  // ---------------------------------------------------------------------------

  Future<int> getLongestStreak() async {
    final db = await database;
    final result = await db.query(
      'stats',
      columns: ['longestStreak'],
      where: 'id = 1',
    );

    if (result.isEmpty) return 0;
    return (result.first['longestStreak'] as int?) ?? 0;
  }

  Future<void> updateLongestStreak(int streak) async {
    final db = await database;
    await db.update('stats', {'longestStreak': streak}, where: 'id = 1');
  }

  // ---------------------------------------------------------------------------
  // Achievements
  // ---------------------------------------------------------------------------

  Future<Map<String, DateTime>> getUnlockedAchievements() async {
    final db = await database;
    final maps = await db.query('unlocked_achievements');

    return {
      for (final map in maps)
        if (map case {
          'achievementId': final String id,
          'unlockedAt': final String unlockedAt,
        })
          id: DateTime.parse(unlockedAt),
    };
  }

  Future<void> unlockAchievements(List<String> achievementIds) async {
    if (achievementIds.isEmpty) return;

    final db = await database;
    final unlockedAt = DateTime.now().toUtc().toIso8601String();

    final batch = db.batch();
    for (final id in achievementIds) {
      batch.insert(
        'unlocked_achievements',
        {'achievementId': id, 'unlockedAt': unlockedAt},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------------------
  // Maintenance
  // ---------------------------------------------------------------------------

  Future<void> clearAllData() async {
    final db = await database;

    await db.transaction<void>((txn) async {
      await txn.delete('sessions');
      await txn.update('stats', {'longestStreak': 0}, where: 'id = 1');
      await txn.delete('unlocked_achievements');
    });
  }

  /// Closes the underlying database connection.
  ///
  /// Used by tests to release a temporary file between cases. Production code
  /// keeps the connection open for the lifetime of the app.
  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
