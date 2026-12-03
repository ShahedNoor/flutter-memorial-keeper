import 'package:memorialkeeper/src/utils/utils.dart';
import '../entities/guest_backup.dart';
import '../repositories/memorial_repository.dart';

/// On sign-in: adopts guest memorials when that needs no question, otherwise
/// reports how many need the user's answer.
class PrepareGuestBackupUseCase implements UseCase<String, GuestBackupOutcome> {
  PrepareGuestBackupUseCase(this._repository);

  final MemorialRepository _repository;

  @override
  FutureEither<GuestBackupOutcome> call(String userId) =>
      _repository.prepareGuestBackup(userId);
}

typedef GuestBackupAnswer = ({String userId, bool backUp});

/// Applies the user's answer: back the guest memorials up to the account,
/// or keep them on this device only (and don't ask again for them).
class AnswerGuestBackupUseCase implements UseCase<GuestBackupAnswer, int> {
  AnswerGuestBackupUseCase(this._repository);

  final MemorialRepository _repository;

  @override
  FutureEither<int> call(GuestBackupAnswer answer) =>
      _repository.answerGuestBackup(answer.userId, backUp: answer.backUp);
}

/// Number of guest memorials on this device (not backed up to any account).
class CountGuestMemorialsUseCase implements UseCase<void, int> {
  CountGuestMemorialsUseCase(this._repository);

  final MemorialRepository _repository;

  @override
  FutureEither<int> call(void _) => _repository.countGuestMemorials();
}
