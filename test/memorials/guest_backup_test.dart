import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:memorialkeeper/src/features/memorials/data/datasources/memorial_local_datasource.dart';
import 'package:memorialkeeper/src/features/memorials/data/models/memorial_model.dart';
import 'package:memorialkeeper/src/features/memorials/data/repositories/memorial_repository_impl.dart';
import 'package:memorialkeeper/src/features/memorials/domain/entities/guest_backup.dart';
import 'package:memorialkeeper/src/services/local_database_service.dart';
import 'package:memorialkeeper/src/services/sync_service.dart';
import 'package:memorialkeeper/src/utils/utils.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The cloud side: which memorial ids the account already has.
class _FakeSync implements SyncService {
  _FakeSync({this.signedIn});

  String? signedIn;
  Set<String> cloudIds = {};

  @override
  String? get currentUserId => signedIn;

  @override
  bool get isAuthenticated => signedIn != null;

  @override
  Future<Set<String>> fetchAccountMemorialIds(String userId) async => cloudIds;

  @override
  FutureEither<SyncResult> sync({String? userId}) async =>
      const Right(SyncResult());

  @override
  Future<void> pushMemorial(String userId, MemorialModel memorial) async {}

  @override
  Future<void> deleteMemorial(String userId, String memorialId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late LocalDatabaseService db;
  late _FakeSync sync;
  late MemorialRepositoryImpl repo;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await LocalDatabaseService.openForTesting(
      databaseFactoryFfi,
      inMemoryDatabasePath,
    );
    sync = _FakeSync();
    repo = MemorialRepositoryImpl(
      localDataSource: MemorialLocalDataSourceImpl(dbService: db),
      syncService: sync,
    );
  });
  tearDown(() async => (await db.database).close());

  Future<void> add(String id, {String? owner}) {
    const t = '2026-12-03T10:00:00.000';
    return db.insertMemorial(ownerId: owner, {
      'id': id,
      'fullName': 'Person $id',
      'category': 'family',
      'relationship': 'father',
      'createdAt': t,
      'updatedAt': t,
    });
  }

  Future<GuestBackupOutcome> prepare(String userId) async =>
      (await repo.prepareGuestBackup(userId)).getOrElse((f) => throw f);

  Future<List<String>> owned(String userId) async => [
        for (final r in await db.getAccountMemorialsRaw(userId))
          r['id'] as String
      ];

  test('no guest memorials: nothing to do', () async {
    await add('a', owner: 'alice');
    expect(await prepare('alice'), isA<GuestBackupNotNeeded>());
  });

  test('new or empty account: guest memorials join it without asking',
      () async {
    await add('g1');
    await add('g2');

    final outcome = await prepare('alice');

    expect(outcome, isA<GuestMemorialsAdopted>());
    expect((outcome as GuestMemorialsAdopted).count, 2);
    expect(await owned('alice'), unorderedEquals(['g1', 'g2']));
  });

  test('guest memorials already in the cloud are adopted silently', () async {
    await add('g1');
    sync.cloudIds = {'g1', 'other'};

    expect(await prepare('alice'), isA<GuestMemorialsAdopted>());
    expect(await owned('alice'), ['g1']);
  });

  test('account with its own memorials: asks, and remembers "keep local"',
      () async {
    await add('g1');
    await add('g2');
    sync.cloudIds = {'cloud-1'};

    final outcome = await prepare('alice');
    expect(outcome, isA<GuestBackupNeedsAnswer>());
    expect((outcome as GuestBackupNeedsAnswer).count, 2);
    expect(await owned('alice'), isEmpty, reason: 'nothing merged yet');

    await repo.answerGuestBackup('alice', backUp: false);
    expect(await prepare('alice'), isA<GuestBackupNotNeeded>());
    expect(await owned('alice'), isEmpty);

    // A different account is still asked.
    expect(await prepare('bob'), isA<GuestBackupNeedsAnswer>());
  });

  test('answering "back up" moves every guest memorial into the account',
      () async {
    await add('g1');
    sync.cloudIds = {'cloud-1'};
    await prepare('alice');

    final added = await repo.answerGuestBackup('alice', backUp: true);

    expect(added.getOrElse((_) => -1), 1);
    expect(await owned('alice'), ['g1']);
  });

  test('each account sees its own memorials plus guest ones, never others',
      () async {
    await add('mine', owner: 'alice');
    await add('theirs', owner: 'bob');
    await add('guest');

    Future<List<String>> visible() async => [
          for (final m in (await repo.getMemorials()).getOrElse((f) => throw f))
            m.id,
        ];

    sync.signedIn = 'alice';
    expect(await visible(), unorderedEquals(['mine', 'guest']));

    sync.signedIn = null;
    expect(await visible(), ['guest']);
  });

  test('memorials added while signed out are guest; signed in, owned',
      () async {
    final repoAdd = repo.addMemorial;
    final now = DateTime(2026, 12, 3);
    final base = MemorialModel.fromMap({
      'id': 'x',
      'fullName': 'X',
      'category': 'family',
      'relationship': 'father',
      'createdAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
    });

    await repoAdd(base);
    expect(await owned('alice'), isEmpty);

    sync.signedIn = 'alice';
    await repoAdd(base.copyWith(id: 'y'));
    expect(await owned('alice'), ['y']);
  });

  test('memorials say whether they are only on this device', () async {
    await add('mine', owner: 'alice');
    await add('guest');
    sync.signedIn = 'alice';

    final byId = {
      for (final m in (await repo.getMemorials()).getOrElse((f) => throw f))
        m.id: m.isOnDeviceOnly,
    };
    expect(byId, {'mine': false, 'guest': true});

    // Backing up clears the mark.
    await repo.answerGuestBackup('alice', backUp: true);
    final guest =
        (await repo.getMemorialById('guest')).getOrElse((f) => throw f);
    expect(guest!.isOnDeviceOnly, isFalse);
  });

  test('add and edit return the saved device-only state', () async {
    final now = DateTime(2026, 12, 3);
    final base = MemorialModel.fromMap({
      'id': 'x',
      'fullName': 'X',
      'category': 'family',
      'relationship': 'father',
      'createdAt': now.toIso8601String(),
      'updatedAt': now.toIso8601String(),
    });

    final added = (await repo.addMemorial(base)).getOrElse((f) => throw f);
    expect(added.isOnDeviceOnly, isTrue);

    // The edit form builds a fresh Memorial without the flag.
    sync.signedIn = 'alice';
    final edited = (await repo.updateMemorial(base.copyWith(fullName: 'Y')))
        .getOrElse((f) => throw f);
    expect(edited.isOnDeviceOnly, isTrue);
    expect(edited.fullName, 'Y');
  });
}
