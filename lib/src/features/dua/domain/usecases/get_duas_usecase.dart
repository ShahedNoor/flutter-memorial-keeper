import 'package:memorialkeeper/src/utils/utils.dart';
import '../entities/dua.dart';
import '../repositories/dua_repository.dart';

/// Reads the saved (or bundled) Duas: instant and works offline.
class GetLocalDuasUseCase implements UseCase<NoParams, List<Dua>> {
  GetLocalDuasUseCase(this._repository);

  final DuaRepository _repository;

  @override
  FutureEither<List<Dua>> call(NoParams params) => _repository.getLocalDuas();
}

/// Downloads the latest published Duas, if any are published.
class RefreshDuasUseCase implements UseCase<NoParams, List<Dua>?> {
  RefreshDuasUseCase(this._repository);

  final DuaRepository _repository;

  @override
  FutureEither<List<Dua>?> call(NoParams params) =>
      _repository.fetchRemoteDuas();
}
