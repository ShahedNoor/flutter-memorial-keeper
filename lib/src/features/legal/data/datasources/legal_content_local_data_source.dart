import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:memorialkeeper/src/services/storage_service.dart';
import 'package:memorialkeeper/src/utils/utils.dart';

import '../../domain/entities/legal_content.dart';
import '../models/legal_content_model.dart';

abstract class LegalContentLocalDataSource {
  /// The text shipped inside the app. Always available.
  Future<LegalContentModel> loadBundled(LegalDocumentType type);

  /// The last version downloaded from Firestore, if any.
  LegalContentModel? readCached(LegalDocumentType type);

  Future<void> saveCached(LegalContentModel content);
}

class LegalContentLocalDataSourceImpl implements LegalContentLocalDataSource {
  static String _cacheKey(LegalDocumentType type) =>
      'legal_content_${type.id}_v1';

  @override
  Future<LegalContentModel> loadBundled(LegalDocumentType type) async {
    final raw =
        await rootBundle.loadString('assets/content/legal/${type.id}.json');
    return LegalContentModel.fromJson(
      type,
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }

  @override
  LegalContentModel? readCached(LegalDocumentType type) {
    final raw = StorageService.instance.getString(_cacheKey(type));
    if (raw == null || raw.isEmpty) return null;
    try {
      return LegalContentModel.fromJson(
        type,
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } on FormatException catch (e) {
      // A corrupt cache is not fatal: the bundled copy takes over.
      AppLogger.warning(
        'Ignoring unreadable cached ${type.id}: ${e.message}',
        category: LogCategory.app,
      );
      return null;
    }
  }

  @override
  Future<void> saveCached(LegalContentModel content) async {
    await StorageService.instance
        .setString(_cacheKey(content.type), jsonEncode(content.toJson()));
  }
}
