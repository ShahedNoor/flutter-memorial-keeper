import 'package:flutter_test/flutter_test.dart';
import 'package:memorialkeeper/src/services/local_database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late LocalDatabaseService db;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await LocalDatabaseService.openForTesting(
      databaseFactoryFfi,
      inMemoryDatabasePath,
    );
  });
  tearDown(() async => (await db.database).close());

  Future<void> add(
    String id, {
    String name = 'Real Person',
    String? note,
    String? owner,
  }) {
    const t = '2026-12-03T10:00:00.000';
    return db.insertMemorial(ownerId: owner, {
      'id': id,
      'fullName': name,
      'category': 'family',
      'relationship': 'father',
      'notesOrDua': note,
      'createdAt': t,
      'updatedAt': t,
    });
  }

  test('deleting while signed out never queues a cloud delete', () async {
    await add('a');
    await db.deleteMemorial('a');

    expect(await db.getAllMemorialsRaw(userId: null), isEmpty);
    expect(await db.getDeletedMemorialIds('anyone'), isEmpty);
  });

  test('deleting while signed in queues it for that account only', () async {
    await add('a');
    await db.deleteMemorial('a', userId: 'alice');

    expect(await db.getDeletedMemorialIds('alice'), ['a']);
    expect(await db.getDeletedMemorialIds('bob'), isEmpty);
  });

  test('tombstones from older builds (no account) are discarded', () async {
    final raw = await db.database;
    await raw.insert(LocalDatabaseService.tableDeletedMemorials, {
      'id': 'old',
      'deletedAt': '2026-12-01T00:00:00.000',
    });
    await db.deleteMemorial('x', userId: 'alice');

    await db.discardUnownedTombstones();

    final left = await raw.query(LocalDatabaseService.tableDeletedMemorials);
    expect(left.map((r) => r['id']), ['x']);
  });

  test('sample cleanup only queues cloud deletes when signed in', () async {
    const name = 'Shafiqur Rahman';
    const note =
        'True friend who stood by through thick and thin. May Allah reunite us in Jannah.';
    await add('s1', name: name, note: note);
    await add('real');

    expect(await db.removeLegacySampleMemorials(), 1);
    expect(await db.getDeletedMemorialIds('alice'), isEmpty);

    await add('s2', name: name, note: note);
    expect(await db.removeLegacySampleMemorials(userId: 'alice'), 1);
    expect(await db.getDeletedMemorialIds('alice'), ['s2']);

    final ids = (await db.getAllMemorialsRaw(userId: null)).map((r) => r['id']);
    expect(ids, ['real']);
  });
}
