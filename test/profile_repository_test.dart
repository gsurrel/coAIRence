import 'dart:io';

import 'package:coairence/data/models/exercise_session.dart';
import 'package:coairence/data/models/result.dart';
import 'package:coairence/data/repositories/profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Builds a database written by a pre-release schema so the repository's
/// upgrade/downgrade paths can be exercised against real on-disk data.
///
/// [patternColumn] names the column legacy schemas used to identify a pattern
/// (`patternName`, before stable pattern IDs existed).
Future<void> createLegacyDatabase({
  required String path,
  required int version,
  required String patternColumn,
}) async {
  final extraColumns = switch (version) {
    3 => ', localHour INTEGER NOT NULL DEFAULT 0',
    _ => '',
  };

  final legacyValues = <String, Object?>{
    patternColumn: 'Box Breathing',
    'timestamp': '2026-01-01T07:00:00.000Z',
    'durationSeconds': 60,
    'cyclesCompleted': 4,
    'distinctWeeks': 1,
    if (version == 3) 'localHour': 7,
  };

  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: version,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE sessions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            $patternColumn TEXT NOT NULL,
            timestamp TEXT NOT NULL,
            durationSeconds INTEGER NOT NULL,
            cyclesCompleted INTEGER NOT NULL,
            distinctWeeks INTEGER DEFAULT NULL$extraColumns
          )
        ''');
        await db.execute('''
          CREATE TABLE stats (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            longestStreak INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.insert('stats', {'id': 1, 'longestStreak': 0});
        await db.insert('sessions', legacyValues);
      },
    ),
  );
  await db.close();
}

void main() {
  late Directory tempDir;
  late String databasePath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('coairence_profile_test');
    databasePath = p.join(tempDir.path, 'profile.db');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  ProfileRepository createRepository() {
    final repository = ProfileRepository(
      databaseFactory: databaseFactoryFfiNoIsolate,
      databasePath: databasePath,
    );
    addTearDown(repository.close);
    return repository;
  }

  /// Unwraps an aggregate result, failing the test with the error details if
  /// the repository reported a [Failure].
  Map<String, dynamic> expectSuccess(Result<Map<String, dynamic>> result) {
    return switch (result) {
      Success(value: final aggregates) => aggregates,
      Failure(:final error, :final stackTrace) => fail(
        'getAggregateStats failed: $error\n$stackTrace',
      ),
    };
  }

  group('ProfileSchemaVersion', () {
    test('current schema version is 2', () {
      expect(ProfileSchemaVersion.current.number, 2);
    });
  });

  group('ProfileRepository', () {
    test('fresh database aggregates inserted sessions', () async {
      final repository = createRepository();

      await repository.insertSession(
        ExerciseSession(
          patternId: 'box_breathing',
          timestamp: DateTime.utc(2026, 12, 9, 7),
          durationSeconds: 60,
          cyclesCompleted: 4,
          localHour: 7,
        ),
      );

      final aggregates = expectSuccess(await repository.getAggregateStats());
      expect(aggregates['totalSessions'], 1);
      expect(aggregates['totalDurationSeconds'], 60);
      expect(aggregates['totalCycles'], 4);
      expect(aggregates['morningSessions'], 1);
      expect(aggregates['distinctPatterns'], 1);

      final recent = await repository.getRecentSessions();
      switch (recent) {
        case Success(value: final sessions):
          expect(sessions, hasLength(1));
          expect(sessions.single.patternId, 'box_breathing');
        case Failure(:final error, :final stackTrace):
          fail('getRecentSessions failed: $error\n$stackTrace');
      }
    });

    test(
      'upgrading from legacy v1 resets data, then accepts new sessions',
      () async {
        await createLegacyDatabase(
          path: databasePath,
          version: 1,
          patternColumn: 'patternName',
        );
        final repository = createRepository();

        // Pre-release databases are intentionally reset instead of migrated.
        final beforeInsert = expectSuccess(
          await repository.getAggregateStats(),
        );
        expect(beforeInsert['totalSessions'], 0);

        await repository.insertSession(
          ExerciseSession(
            patternId: 'box_breathing',
            timestamp: DateTime.utc(2026, 12, 9, 7),
            durationSeconds: 120,
            cyclesCompleted: 8,
            localHour: 7,
          ),
        );

        final afterInsert = expectSuccess(await repository.getAggregateStats());
        expect(afterInsert['totalSessions'], 1);
        expect(afterInsert['totalDurationSeconds'], 120);
        expect(afterInsert['totalCycles'], 8);
      },
    );

    test('downgrading from v3 resets data', () async {
      await createLegacyDatabase(
        path: databasePath,
        version: 3,
        patternColumn: 'patternName',
      );
      final repository = createRepository();

      final aggregates = expectSuccess(await repository.getAggregateStats());
      expect(aggregates['totalSessions'], 0);
    });
  });
}
