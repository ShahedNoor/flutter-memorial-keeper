import 'dart:async';
import 'package:memorialkeeper/src/services/sync_service.dart';
import 'package:memorialkeeper/src/utils/utils.dart';
import '../../domain/entities/guest_backup.dart';
import '../../domain/entities/memorial.dart';
import '../../domain/repositories/memorial_repository.dart';
import '../datasources/memorial_local_datasource.dart';
import '../models/memorial_model.dart';

class MemorialRepositoryImpl implements MemorialRepository {
  MemorialRepositoryImpl({
    MemorialLocalDataSource? localDataSource,
    SyncService? syncService,
  })  : _localDataSource = localDataSource ?? MemorialLocalDataSourceImpl(),
        _syncService = syncService ?? SyncService.instance;

  final MemorialLocalDataSource _localDataSource;
  final SyncService _syncService;

  @override
  FutureEither<List<Memorial>> getMemorials({
    String? category,
    String? searchQuery,
  }) async {
    return runTask(
      () async {
        final models = await _localDataSource.getMemorials(
          userId: _syncService.currentUserId,
          category: category,
          searchQuery: searchQuery,
        );
        return models.map((m) => m.toEntity()).toList();
      },
      operation: 'getMemorials',
      category: LogCategory.app,
    );
  }

  @override
  FutureEither<Memorial?> getMemorialById(String id) async {
    return runTask(
      () async {
        final model = await _localDataSource.getMemorialById(id);
        return model?.toEntity();
      },
      operation: 'getMemorialById',
      category: LogCategory.app,
    );
  }

  @override
  FutureEither<Memorial> addMemorial(Memorial memorial) async {
    return runTask(
      () async {
        final status =
            _syncService.isAuthenticated ? 'synced' : 'pending_create';
        final model = MemorialModel.fromEntity(memorial.copyWith(
          syncStatus: status,
          updatedAt: DateTime.now(),
        ));

        // 1. Always save to local SQLite first (instant UI, offline
        //    tolerance), owned by the signed-in account or as a guest.
        final userId = _syncService.currentUserId;
        await _localDataSource.insertMemorial(model, ownerId: userId);

        // 2. If authenticated, attempt background cloud upload
        if (userId != null) {
          unawaited(_syncService.pushMemorial(userId, model));
        }

        return model.copyWith(isOnDeviceOnly: userId == null);
      },
      operation: 'addMemorial',
      category: LogCategory.app,
    );
  }

  @override
  FutureEither<Memorial> updateMemorial(Memorial memorial) async {
    return runTask(
      () async {
        final status =
            _syncService.isAuthenticated ? 'synced' : 'pending_update';
        final model = MemorialModel.fromEntity(memorial.copyWith(
          syncStatus: status,
          updatedAt: DateTime.now(),
        ));

        // 1. Always save to local SQLite first
        await _localDataSource.updateMemorial(model);

        // 2. If authenticated, attempt background cloud upload
        final userId = _syncService.currentUserId;
        if (userId != null) {
          unawaited(_syncService.pushMemorial(userId, model));
        }

        // Re-read so the entity keeps its device-only state (the edit form
        // builds a fresh Memorial that doesn't carry it).
        final saved = await _localDataSource.getMemorialById(model.id);
        return saved ?? model;
      },
      operation: 'updateMemorial',
      category: LogCategory.app,
    );
  }

  @override
  FutureEither<void> deleteMemorial(String id) async {
    return runTask(
      () async {
        // 1. Delete locally; signed in, also record a tombstone for this
        //    account so a failed cloud delete is retried on the next sync.
        final userId = _syncService.currentUserId;
        await _localDataSource.deleteMemorial(id, userId: userId);

        // 2. If authenticated, delete from cloud
        if (userId != null) {
          unawaited(_syncService.deleteMemorial(userId, id));
        }
      },
      operation: 'deleteMemorial',
      category: LogCategory.app,
    );
  }

  @override
  FutureEither<void> toggleFavorite(String id) async {
    return runTask(
      () async {
        await _localDataSource.toggleFavorite(id);

        // If authenticated, push updated state to cloud
        final userId = _syncService.currentUserId;
        if (userId != null) {
          final updated = await _localDataSource.getMemorialById(id);
          if (updated != null) {
            unawaited(_syncService.pushMemorial(userId, updated));
          }
        }
      },
      operation: 'toggleFavorite',
      category: LogCategory.app,
    );
  }

  @override
  FutureEither<dynamic> syncMemorials({String? userId}) async {
    return _syncService.sync(userId: userId);
  }

  @override
  FutureEither<GuestBackupOutcome> prepareGuestBackup(String userId) async {
    return runTask(
      () async {
        final guests = await _localDataSource.getGuestMemorials();
        if (guests.isEmpty) return const GuestBackupNotNeeded();

        final inCloud = await _syncService.fetchAccountMemorialIds(userId);

        // Already in this account's cloud (an earlier install): theirs.
        final known = [
          for (final m in guests)
            if (inCloud.contains(m.id)) m.id,
        ];
        var adopted = await _localDataSource.adoptGuestMemorials(
          userId,
          ids: known,
        );
        final rest = guests.length - known.length;
        if (rest == 0) return GuestMemorialsAdopted(adopted);

        // Nothing in the account to merge with (e.g. a brand-new account):
        // these simply become its data, no question asked.
        if (inCloud.isEmpty) {
          adopted += await _localDataSource.adoptGuestMemorials(userId);
          return GuestMemorialsAdopted(adopted);
        }

        // Both sides have data: ask, unless already answered for these.
        final declined = await _localDataSource.getGuestIdsDeclinedBy(userId);
        final unanswered = guests
            .where((m) => !inCloud.contains(m.id) && !declined.contains(m.id))
            .length;
        if (unanswered == 0) {
          return adopted > 0
              ? GuestMemorialsAdopted(adopted)
              : const GuestBackupNotNeeded();
        }
        return GuestBackupNeedsAnswer(rest);
      },
      operation: 'prepareGuestBackup',
      category: LogCategory.database,
    );
  }

  @override
  FutureEither<int> answerGuestBackup(
    String userId, {
    required bool backUp,
  }) async {
    return runTask(
      () async {
        if (backUp) return _localDataSource.adoptGuestMemorials(userId);
        await _localDataSource.declineGuestBackup(userId);
        return 0;
      },
      operation: 'answerGuestBackup',
      category: LogCategory.database,
    );
  }

  @override
  FutureEither<int> countGuestMemorials() async {
    return runTask(
      () async => (await _localDataSource.getGuestMemorials()).length,
      operation: 'countGuestMemorials',
      category: LogCategory.database,
    );
  }
}
