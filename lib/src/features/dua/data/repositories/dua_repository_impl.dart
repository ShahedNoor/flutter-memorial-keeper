import 'package:memorialkeeper/src/utils/utils.dart';
import '../../domain/entities/dua.dart';
import '../../domain/repositories/dua_repository.dart';
import '../datasources/dua_local_datasource.dart';
import '../datasources/dua_remote_datasource.dart';

class DuaRepositoryImpl implements DuaRepository {
  final DuaLocalDataSource _localDataSource;
  final DuaRemoteDataSource _remoteDataSource;

  DuaRepositoryImpl({
    DuaLocalDataSource? localDataSource,
    DuaRemoteDataSource? remoteDataSource,
  })  : _localDataSource = localDataSource ?? DuaLocalDataSourceImpl(),
        _remoteDataSource = remoteDataSource ?? DuaRemoteDataSourceImpl();

  @override
  FutureEither<List<Dua>> getLocalDuas() => runTask(
        () async {
          final cached = _localDataSource.getCachedDuas();
          final list = cached.isNotEmpty
              ? cached
              : await _localDataSource.loadBundledDuas();
          return list.map((d) => d.toEntity()).toList();
        },
        operation: 'duas.getLocal',
      );

  @override
  FutureEither<List<Dua>?> fetchRemoteDuas() => runTask(
        () async {
          final remote = await _remoteDataSource.fetchDuasFromFirestore();
          // An empty collection means nothing is published yet: keep the
          // saved list rather than showing an empty screen.
          if (remote.isEmpty) return null;
          await _localDataSource.cacheDuas(remote);
          return remote.map((d) => d.toEntity()).toList();
        },
        operation: 'duas.fetchRemote',
        category: LogCategory.network,
      );
}
