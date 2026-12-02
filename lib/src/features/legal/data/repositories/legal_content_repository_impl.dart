import 'package:memorialkeeper/src/utils/utils.dart';

import '../../domain/entities/legal_content.dart';
import '../../domain/repositories/legal_content_repository.dart';
import '../datasources/legal_content_local_data_source.dart';
import '../datasources/legal_content_remote_data_source.dart';

class LegalContentRepositoryImpl implements LegalContentRepository {
  LegalContentRepositoryImpl({
    LegalContentLocalDataSource? local,
    LegalContentRemoteDataSource? remote,
  })  : _local = local ?? LegalContentLocalDataSourceImpl(),
        _remote = remote ?? LegalContentRemoteDataSourceImpl();

  final LegalContentLocalDataSource _local;
  final LegalContentRemoteDataSource _remote;

  @override
  FutureEither<LegalContent> getLocal(LegalDocumentType type) => runTask(
        () async {
          final bundled = await _local.loadBundled(type);
          final cached = _local.readCached(type);
          // Prefer the download, unless an app update shipped newer text.
          final best =
              cached != null && !bundled.updatedAt.isAfter(cached.updatedAt)
                  ? cached
                  : bundled;
          return best.toEntity();
        },
        operation: 'legal.getLocal',
        context: {'type': type.id},
      );

  @override
  FutureEither<LegalContent?> fetchRemote(LegalDocumentType type) => runTask(
        () async {
          final remote = await _remote.fetch(type);
          if (remote == null) return null;
          await _local.saveCached(remote);
          return remote.toEntity();
        },
        operation: 'legal.fetchRemote',
        category: LogCategory.network,
        context: {'type': type.id},
      );
}
