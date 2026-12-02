import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:memorialkeeper/src/config/app_config.dart';

import '../../domain/entities/legal_content.dart';
import '../models/legal_content_model.dart';

abstract class LegalContentRemoteDataSource {
  /// Reads `content/<type>` from the server. `null` when it doesn't exist.
  Future<LegalContentModel?> fetch(LegalDocumentType type);
}

class LegalContentRemoteDataSourceImpl implements LegalContentRemoteDataSource {
  /// Offline, Firestore can wait a long time before failing. The saved copy
  /// is already on screen, so give up quickly instead.
  static const Duration _timeout = Duration(seconds: 12);

  @override
  Future<LegalContentModel?> fetch(LegalDocumentType type) async {
    final snapshot = await AppConfig.firestore
        .collection('content')
        .doc(type.id)
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    final data = snapshot.data();
    if (data == null) return null;
    return LegalContentModel.fromJson(type, data);
  }
}
