import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../config/app_config.dart';
import '../features/memorials/data/datasources/memorial_remote_datasource.dart';
import '../features/memorials/data/datasources/memorial_remote_datasource_impl.dart';
import '../features/memorials/data/models/memorial_model.dart';
import '../utils/utils.dart';
import 'local_database_service.dart';
import 'memorial_photo_service.dart';

class SyncResult {
  final int pushedCount;
  final int pulledCount;
  final int deletedCount;
  final String message;

  const SyncResult({
    this.pushedCount = 0,
    this.pulledCount = 0,
    this.deletedCount = 0,
    this.message = 'Sync completed successfully',
  });

  bool get hasChanges => pushedCount > 0 || pulledCount > 0 || deletedCount > 0;
}

class SyncService {
  SyncService._({
    LocalDatabaseService? dbService,
    MemorialRemoteDataSource? remoteDataSource,
    FirebaseAuth? auth,
    MemorialPhotoService? photos,
  })  : _dbService = dbService ?? LocalDatabaseService.instance,
        _photos = photos ?? MemorialPhotoService.instance,
        _remoteDataSource = remoteDataSource ?? MemorialRemoteDataSourceImpl(),
        _authOverride = auth;

  static final SyncService instance = SyncService._();

  /// A sync service over [dbService] and a fake [remoteDataSource], for
  /// tests (always pass `userId` to [sync]).
  @visibleForTesting
  factory SyncService.forTesting({
    required LocalDatabaseService dbService,
    required MemorialRemoteDataSource remoteDataSource,
  }) =>
      SyncService._(dbService: dbService, remoteDataSource: remoteDataSource);

  final LocalDatabaseService _dbService;
  final MemorialPhotoService _photos;
  final MemorialRemoteDataSource _remoteDataSource;
  final FirebaseAuth? _authOverride;
  FirebaseAuth get _auth => _authOverride ?? AppConfig.firebaseAuth;

  String? get currentUserId => _auth.currentUser?.uid;
  bool get isAuthenticated => currentUserId != null;

  /// Two-way sync of [userId]'s memorials (default: the signed-in account)
  /// between this device and Firestore. Only memorials owned by that account
  /// take part: guest memorials and other accounts' memorials are never
  /// uploaded, and nothing is deleted from the cloud except deletions that
  /// account made on this device. Conflicts: the newer `updatedAt` wins.
  FutureEither<SyncResult> sync({String? userId}) {
    return runTask(
      () async {
        final targetUserId = userId ?? currentUserId;
        if (targetUserId == null || targetUserId.isEmpty) {
          AppLogger.info(
            'Sync skipped: User is unauthenticated (using local storage)',
            category: LogCategory.database,
          );
          return const SyncResult(
            message: 'Unauthenticated: Local storage active',
          );
        }

        AppLogger.info(
          'Starting synchronization for user $targetUserId',
          category: LogCategory.database,
        );

        int pushedCount = 0;
        int pulledCount = 0;
        int deletedCount = 0;

        // 0. Housekeeping: drop unedited sample memorials from old builds
        //    (tombstoned for this account, so step 1 deletes their cloud
        //    copies) and tombstones that belong to no account.
        await _dbService.removeLegacySampleMemorials(userId: targetUserId);
        await _dbService.discardUnownedTombstones();

        // 1. Apply this account's deletions to its cloud.
        final deletedIds = await _dbService.getDeletedMemorialIds(targetUserId);
        for (final id in deletedIds) {
          try {
            await _remoteDataSource.deleteMemorial(targetUserId, id);
            await _dbService.clearDeletedMemorial(id);
            deletedCount++;
          } catch (e) {
            AppLogger.warning(
              'Failed to delete remote memorial $id: $e',
              category: LogCategory.database,
            );
          }
        }

        // 2. This account's memorials on the device and in the cloud.
        final localRows = await _dbService.getAccountMemorialsRaw(targetUserId);
        final localMap = {
          for (final r in localRows)
            r['id'].toString(): MemorialModel.fromMap(r),
        };
        final remoteList = await _remoteDataSource.fetchMemorials(targetUserId);
        final remoteMap = {for (final m in remoteList) m.id: m};

        // 3. Device -> cloud: new here, or newer here.
        for (final local in localMap.values) {
          final remote = remoteMap[local.id];
          if (remote == null || local.updatedAt.isAfter(remote.updatedAt)) {
            if (await _push(targetUserId, local)) pushedCount++;
          } else if (remote.updatedAt.isAfter(local.updatedAt)) {
            await _dbService.upsertMemorial(
              remote.toMap(),
              ownerId: targetUserId,
            );
            pulledCount++;
          } else if (local.syncStatus != 'synced') {
            await _dbService.markMemorialSynced(local.id);
          }
        }

        // 4. Cloud -> device: memorials this device doesn't have yet.
        for (final remote in remoteMap.values) {
          if (localMap.containsKey(remote.id)) continue;

          // An unedited sample from an old build that only the cloud still
          // has (e.g. pushed by another device): delete it, don't pull it.
          if (LocalDatabaseService.isLegacySample(
            fullName: remote.fullName,
            notesOrDua: remote.notesOrDua,
            createdAt: remote.createdAt,
            updatedAt: remote.updatedAt,
          )) {
            try {
              await _remoteDataSource.deleteMemorial(targetUserId, remote.id);
              deletedCount++;
            } catch (e) {
              AppLogger.warning(
                'Failed to delete sample memorial ${remote.id} from cloud: $e',
                category: LogCategory.database,
              );
            }
            continue;
          }

          await _dbService.upsertMemorial(remote.toMap(),
              ownerId: targetUserId);
          pulledCount++;
        }

        final result = SyncResult(
          pushedCount: pushedCount,
          pulledCount: pulledCount,
          deletedCount: deletedCount,
          message:
              'Synced: $pushedCount uploaded, $pulledCount downloaded, $deletedCount removed',
        );

        AppLogger.success(
          'Synchronization finished: ${result.message}',
          category: LogCategory.database,
        );

        return result;
      },
      operation: 'syncService.sync',
      category: LogCategory.database,
    );
  }

  /// Ids of [userId]'s memorials in the cloud, ignoring unedited samples
  /// from old builds (sync deletes those).
  Future<Set<String>> fetchAccountMemorialIds(String userId) async {
    final remote = await _remoteDataSource.fetchMemorials(userId);
    return {
      for (final m in remote)
        if (!LocalDatabaseService.isLegacySample(
          fullName: m.fullName,
          notesOrDua: m.notesOrDua,
          createdAt: m.createdAt,
          updatedAt: m.updatedAt,
        ))
          m.id,
    };
  }

  /// Uploads [memorial]'s device-only photos, saves their URLs on the
  /// device, then writes the memorial to [userId]'s cloud. False on failure
  /// (the memorial stays pending and the next sync retries).
  Future<bool> _push(String userId, MemorialModel memorial) async {
    try {
      final withUrls = await _photos.uploadDevicePhotos(userId, memorial);
      if (!identical(withUrls, memorial)) {
        await _dbService.updateMemorial(withUrls.id, withUrls.toMap());
      }
      await _remoteDataSource.upsertMemorial(userId, withUrls);
      await _dbService.markMemorialSynced(withUrls.id);
      return true;
    } catch (e) {
      AppLogger.warning(
        'Failed to push memorial ${memorial.id} to cloud: $e (will sync later)',
        category: LogCategory.database,
      );
      return false;
    }
  }

  /// Push a single memorial to remote in the background.
  Future<void> pushMemorial(String userId, MemorialModel memorial) async {
    await _push(userId, memorial);
  }

  /// Delete a single memorial from remote in the background.
  Future<void> deleteMemorial(String userId, String memorialId) async {
    try {
      await _remoteDataSource.deleteMemorial(userId, memorialId);
      await _dbService.clearDeletedMemorial(memorialId);
    } catch (e) {
      AppLogger.warning(
        'Background delete failed for memorial $memorialId: $e (tombstone retained)',
        category: LogCategory.database,
      );
    }
  }
}
