import 'package:memorialkeeper/src/services/local_database_service.dart';
import '../models/memorial_model.dart';

abstract class MemorialLocalDataSource {
  /// Memorials visible to [userId] (null: signed out): that account's plus
  /// guest memorials.
  Future<List<MemorialModel>> getMemorials({
    required String? userId,
    String? category,
    String? searchQuery,
  });
  Future<MemorialModel?> getMemorialById(String id);

  /// [ownerId]: the signed-in account, or null for a guest memorial.
  Future<void> insertMemorial(MemorialModel memorial, {String? ownerId});
  Future<void> updateMemorial(MemorialModel memorial);

  /// [userId]: the signed-in account, so sync can delete the cloud copy.
  Future<void> deleteMemorial(String id, {String? userId});
  Future<void> toggleFavorite(String id);

  /// Guest memorials (made while signed out, in no account yet).
  Future<List<MemorialModel>> getGuestMemorials();

  /// Ids of guest memorials [userId] already chose not to back up.
  Future<Set<String>> getGuestIdsDeclinedBy(String userId);

  /// Moves guest memorials into [userId] (all, or only [ids]).
  Future<int> adoptGuestMemorials(String userId, {List<String>? ids});

  /// Remembers [userId] chose to keep the current guest memorials local.
  Future<void> declineGuestBackup(String userId);
}

class MemorialLocalDataSourceImpl implements MemorialLocalDataSource {
  final LocalDatabaseService _dbService;

  MemorialLocalDataSourceImpl({LocalDatabaseService? dbService})
      : _dbService = dbService ?? LocalDatabaseService.instance;

  @override
  Future<List<MemorialModel>> getMemorials({
    required String? userId,
    String? category,
    String? searchQuery,
  }) async {
    final rows = await _dbService.getMemorials(
      userId: userId,
      category: category,
      searchQuery: searchQuery,
    );
    return rows.map((e) => MemorialModel.fromMap(e)).toList();
  }

  @override
  Future<MemorialModel?> getMemorialById(String id) async {
    final row = await _dbService.getMemorialById(id);
    if (row == null) return null;
    return MemorialModel.fromMap(row);
  }

  @override
  Future<void> insertMemorial(MemorialModel memorial, {String? ownerId}) async {
    await _dbService.insertMemorial(memorial.toMap(), ownerId: ownerId);
  }

  @override
  Future<void> updateMemorial(MemorialModel memorial) async {
    await _dbService.updateMemorial(memorial.id, memorial.toMap());
  }

  @override
  Future<void> deleteMemorial(String id, {String? userId}) async {
    await _dbService.deleteMemorial(id, userId: userId);
  }

  @override
  Future<void> toggleFavorite(String id) async {
    await _dbService.toggleFavorite(id);
  }

  @override
  Future<List<MemorialModel>> getGuestMemorials() async {
    final rows = await _dbService.getGuestMemorialsRaw();
    return rows.map(MemorialModel.fromMap).toList();
  }

  @override
  Future<Set<String>> getGuestIdsDeclinedBy(String userId) async {
    final rows = await _dbService.getGuestMemorialsRaw();
    return {
      for (final r in rows)
        if (r['backupDeclinedBy'] == userId) r['id'].toString(),
    };
  }

  @override
  Future<int> adoptGuestMemorials(String userId, {List<String>? ids}) =>
      _dbService.adoptGuestMemorials(userId, ids: ids);

  @override
  Future<void> declineGuestBackup(String userId) =>
      _dbService.declineGuestBackup(userId);
}
