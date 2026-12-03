import 'package:flutter_test/flutter_test.dart';
import 'package:memorialkeeper/src/features/memorials/data/datasources/memorial_remote_datasource.dart';
import 'package:memorialkeeper/src/features/memorials/data/models/memorial_model.dart';
import 'package:memorialkeeper/src/services/local_database_service.dart';
import 'package:memorialkeeper/src/services/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// An in-memory Firestore: userId -> memorial id -> memorial.
class _FakeCloud implements MemorialRemoteDataSource {
  final docs = <String, Map<String, MemorialModel>>{};

  Map<String, MemorialModel> of(String userId) =>
      docs.putIfAbsent(userId, () => {});

  @override
  Future<List<MemorialModel>> fetchMemorials(String userId) async =>
      of(userId).values.toList();

  @override
  Future<void> upsertMemorial(String userId, MemorialModel m) async =>
      of(userId)[m.id] = m;

  @override
  Future<void> deleteMemorial(String userId, String id) async =>
      of(userId).remove(id);

  @override
  Future<void> batchUpsertMemorials(String u, List<MemorialModel> ms) async {
    for (final m in ms) {
      await upsertMemorial(u, m);
    }
  }

  @override
  Future<void> batchDeleteMemorials(String u, List<String> ids) async {
    for (final id in ids) {
      await deleteMemorial(u, id);
    }
  }
}

MemorialModel memorial(String id) => MemorialModel.fromMap({
      'id': id,
      'fullName': 'Person $id',
      'category': 'family',
      'relationship': 'father',
      'createdAt': '2026-12-03T10:00:00.000',
      'updatedAt': '2026-12-03T10:00:00.000',
    });

void main() {
  late LocalDatabaseService db;
  late _FakeCloud cloud;
  late SyncService sync;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await LocalDatabaseService.openForTesting(
      databaseFactoryFfi,
      inMemoryDatabasePath,
    );
    cloud = _FakeCloud();
    sync = SyncService.forTesting(dbService: db, remoteDataSource: cloud);
  });
  tearDown(() async => (await db.database).close());

  Future<Set<String>> owned(String u) async =>
      {for (final r in await db.getAccountMemorialsRaw(u)) r['id'] as String};

  test('merges both ways and never deletes the other side', () async {
    await db.insertMemorial(memorial('local').toMap(), ownerId: 'alice');
    cloud.of('alice')['cloud'] = memorial('cloud');

    await sync.sync(userId: 'alice');

    expect(cloud.of('alice').keys, unorderedEquals(['local', 'cloud']));
    expect(await owned('alice'), {'local', 'cloud'});
  });

  test('guest memorials and other accounts are never uploaded', () async {
    await db.insertMemorial(memorial('guest').toMap(), ownerId: null);
    await db.insertMemorial(memorial('bobs').toMap(), ownerId: 'bob');

    await sync.sync(userId: 'alice');

    expect(cloud.of('alice'), isEmpty);
    expect((await db.getGuestMemorialsRaw()).single['id'], 'guest');
  });

  test('a deletion made while signed out never reaches the cloud', () async {
    cloud.of('alice')['a'] = memorial('a');
    await sync.sync(userId: 'alice'); // downloads "a" for alice

    await db.deleteMemorial('a'); // signed out: no account recorded
    await sync.sync(userId: 'alice');

    expect(cloud.of('alice').keys, ['a']);
    expect(await owned('alice'), {'a'}, reason: 'restored from the cloud');
  });

  test("a signed-in deletion only applies to that account's cloud", () async {
    cloud.of('alice')['a'] = memorial('a');
    cloud.of('bob')['a'] = memorial('a');
    await sync.sync(userId: 'alice');

    await db.deleteMemorial('a', userId: 'alice');
    await sync.sync(userId: 'bob');
    expect(cloud.of('alice').keys, ['a'], reason: "bob's sync leaves alice");

    await sync.sync(userId: 'alice');
    expect(cloud.of('alice'), isEmpty);
    expect(cloud.of('bob').keys, ['a']);
  });
}
