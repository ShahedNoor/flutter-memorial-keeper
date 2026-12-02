import 'package:memorialkeeper/src/utils/utils.dart';
import '../entities/dua.dart';

/// Duas, offline first: the saved list shows instantly, and Firestore
/// (edited from the admin panel) refreshes it in the background.
abstract class DuaRepository {
  /// The last downloaded list, or the Duas bundled with the app.
  FutureEither<List<Dua>> getLocalDuas();

  /// Downloads the published Duas and saves them for offline use.
  /// Returns `null` when nothing is published in Firestore yet.
  FutureEither<List<Dua>?> fetchRemoteDuas();
}
