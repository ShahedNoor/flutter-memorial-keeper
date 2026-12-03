import 'package:memorialkeeper/src/utils/utils.dart';
import '../entities/guest_backup.dart';
import '../entities/memorial.dart';

abstract class MemorialRepository {
  /// Fetch all memorials with optional category and search query filters
  FutureEither<List<Memorial>> getMemorials({
    String? category,
    String? searchQuery,
  });

  /// Get a single memorial by ID
  FutureEither<Memorial?> getMemorialById(String id);

  /// Add a new memorial
  FutureEither<Memorial> addMemorial(Memorial memorial);

  /// Update an existing memorial
  FutureEither<Memorial> updateMemorial(Memorial memorial);

  /// Delete a memorial by ID
  FutureEither<void> deleteMemorial(String id);

  /// Toggle favorite status of a memorial
  FutureEither<void> toggleFavorite(String id);

  /// Synchronize memorials between local SQLite and remote Firestore
  FutureEither<dynamic> syncMemorials({String? userId});

  /// On sign-in of [userId]: adopts guest memorials when no question is
  /// needed (empty account, or already in its cloud); otherwise says how
  /// many need the user's answer.
  FutureEither<GuestBackupOutcome> prepareGuestBackup(String userId);

  /// Backs the guest memorials up to [userId] ([backUp]) or keeps them on
  /// this device only. Returns how many were added to the account.
  FutureEither<int> answerGuestBackup(String userId, {required bool backUp});

  /// Guest memorials on this device (in no account yet).
  FutureEither<int> countGuestMemorials();
}
