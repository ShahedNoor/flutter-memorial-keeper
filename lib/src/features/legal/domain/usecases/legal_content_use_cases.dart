import 'package:memorialkeeper/src/utils/utils.dart';

import '../entities/legal_content.dart';
import '../repositories/legal_content_repository.dart';

/// Reads the copy saved on the device (instant, works offline).
class GetLocalLegalContentUseCase
    implements UseCase<LegalDocumentType, LegalContent> {
  GetLocalLegalContentUseCase(this._repository);

  final LegalContentRepository _repository;

  @override
  FutureEither<LegalContent> call(LegalDocumentType type) =>
      _repository.getLocal(type);
}

/// Downloads the latest published version, if there is one.
class RefreshLegalContentUseCase
    implements UseCase<LegalDocumentType, LegalContent?> {
  RefreshLegalContentUseCase(this._repository);

  final LegalContentRepository _repository;

  @override
  FutureEither<LegalContent?> call(LegalDocumentType type) =>
      _repository.fetchRemote(type);
}
