import 'package:memorialkeeper/src/utils/utils.dart';
import 'package:memorialkeeper/src/features/auth/domain/repositories/auth_repository.dart';

class DeleteAccountUseCase implements UseCase<NoParams, void> {
  DeleteAccountUseCase(this._repository);

  final AuthRepository _repository;

  @override
  FutureEither<void> call(NoParams params) {
    return _repository.deleteAccount();
  }
}
