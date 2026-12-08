// Regression: rows inserted with the column DEFAULT `CURRENT_TIMESTAMP`
// get `updated_at` like "2026-11-29 10:00:00" (space separator, no Z),
// while the push cursor is stored as ISO-8601 ("2026-11-29T09:00:00.000Z").
// `_pushTable` compares them as TEXT, and ' ' sorts before 'T', so a fresh
// insert made the same UTC day as the cursor looked *older* than the cursor
// and was silently skipped until the next UTC day.
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/db/local_db.dart';
import 'package:bismillah_constructions/shared/data/repositories/entity_repository.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';

late Database _db;
late EntityRepository _entities;
late LedgerRepository _ledger;

Future<List<Map<String, Object?>>> _pushWindow(String table) async {
  // Mirrors SyncService._pushTable's selection exactly.
  final cursor = await _entities.pushCursor(table);
  final cursorStr = cursor!.toUtc().toIso8601String();
  return _db.query(table, where: 'updated_at > ?', whereArgs: [cursorStr]);
}

void main() {
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    _db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      ),
    );
    await LocalDb.instance.applySchemaForTests(_db);
    await _db.insert('app_settings', {'key': 'device_id', 'value': 'dev'},
        conflictAlgorithm: ConflictAlgorithm.replace);
    _entities = EntityRepository(_db);
    _ledger = LedgerRepository(_db);
  });
  tearDown(() => _db.close());

  test('rows inserted after the push cursor are inside the push window',
      () async {
    final cursor = DateTime.now().toUtc().subtract(const Duration(minutes: 1));
    for (final t in ['projects', 'journal_entries', 'material_inventory']) {
      await _entities.setPushCursor(t, cursor);
    }

    final p = await _entities.createProject(
      name: 'Window test',
      model: ProjectModel.withMaterial,
      budget: 1000,
    );
    await _ledger.postReceiveFromProject(
      amount: 500,
      projectId: p.id,
      receivedInto: Accounts.cash,
    );

    expect(await _pushWindow('projects'), hasLength(1));
    expect(await _pushWindow('journal_entries'), hasLength(2));
  });

  test('inserted rows carry an ISO-8601 UTC updated_at', () async {
    final p = await _entities.createProject(
      name: 'Format test',
      model: ProjectModel.withMaterial,
      budget: 1000,
    );
    await _ledger.postReceiveFromProject(
      amount: 500,
      projectId: p.id,
      receivedInto: Accounts.cash,
    );
    final iso = RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?Z$');
    for (final t in ['projects', 'journal_entries']) {
      for (final r in await _db.query(t)) {
        expect(r['updated_at'] as String, matches(iso), reason: t);
      }
    }
  });
}
