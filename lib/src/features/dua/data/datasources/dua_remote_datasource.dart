import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:memorialkeeper/src/config/app_config.dart';

import '../models/dua_model.dart';

abstract class DuaRemoteDataSource {
  /// Published Duas from the `duas` collection, sorted by `order`.
  /// Throws when offline or on timeout; the caller keeps the saved list.
  Future<List<DuaModel>> fetchDuasFromFirestore();
}

class DuaRemoteDataSourceImpl implements DuaRemoteDataSource {
  /// The saved list is already on screen, so don't wait long offline.
  static const Duration _timeout = Duration(seconds: 12);

  @override
  Future<List<DuaModel>> fetchDuasFromFirestore() async {
    final snapshot = await AppConfig.firestore
        .collection('duas')
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);

    return snapshot.docs
        // Drafts from the admin panel set `published: false`.
        .where((doc) => doc.data()['published'] != false)
        .map((doc) => DuaModel.fromJson(doc.data(), doc.id))
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
  }
}
