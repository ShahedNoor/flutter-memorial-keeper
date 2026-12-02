import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:memorialkeeper/src/services/storage_service.dart';
import 'package:memorialkeeper/src/utils/utils.dart';

import '../models/dua_model.dart';

abstract class DuaLocalDataSource {
  /// The last list downloaded from Firestore; empty when there is none.
  List<DuaModel> getCachedDuas();
  Future<void> cacheDuas(List<DuaModel> duas);

  /// The Duas shipped inside the app (`assets/content/duas.json`).
  Future<List<DuaModel>> loadBundledDuas();
}

class DuaLocalDataSourceImpl implements DuaLocalDataSource {
  static const String _duasCacheKey = 'cached_duas_v1';
  static const String _bundledAsset = 'assets/content/duas.json';

  @override
  List<DuaModel> getCachedDuas() {
    final cachedJson = StorageService.instance.getString(_duasCacheKey);
    if (cachedJson == null || cachedJson.trim().isEmpty) return const [];
    try {
      return _parseList(cachedJson);
    } on FormatException catch (e) {
      // A corrupt cache is not fatal: the bundled Duas take over.
      AppLogger.warning(
        'Ignoring unreadable cached Duas: ${e.message}',
        category: LogCategory.app,
      );
      return const [];
    }
  }

  @override
  Future<void> cacheDuas(List<DuaModel> duas) async {
    final encoded = jsonEncode(duas.map((d) => d.toJson()).toList());
    await StorageService.instance.setString(_duasCacheKey, encoded);
  }

  @override
  Future<List<DuaModel>> loadBundledDuas() async =>
      _parseList(await rootBundle.loadString(_bundledAsset));

  static List<DuaModel> _parseList(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Expected a JSON list of Duas');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(DuaModel.fromJson)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
  }
}
