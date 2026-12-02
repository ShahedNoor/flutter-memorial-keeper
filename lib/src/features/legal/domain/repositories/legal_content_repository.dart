import 'package:memorialkeeper/src/utils/utils.dart';

import '../entities/legal_content.dart';

/// Legal pages, offline first: the saved copy shows instantly, and Firestore
/// (edited from the admin panel) refreshes it in the background.
abstract class LegalContentRepository {
  /// The best copy on the device: the last download, or the text bundled
  /// with the app when that is newer (or nothing was downloaded yet).
  FutureEither<LegalContent> getLocal(LegalDocumentType type);

  /// Downloads the latest version and saves it for offline use.
  /// Returns `null` when the document isn't published in Firestore yet.
  FutureEither<LegalContent?> fetchRemote(LegalDocumentType type);
}
