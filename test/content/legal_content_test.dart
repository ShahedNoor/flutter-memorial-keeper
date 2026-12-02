import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memorialkeeper/src/features/legal/data/datasources/legal_content_local_data_source.dart';
import 'package:memorialkeeper/src/features/legal/data/datasources/legal_content_remote_data_source.dart';
import 'package:memorialkeeper/src/features/legal/data/models/legal_content_model.dart';
import 'package:memorialkeeper/src/features/legal/data/repositories/legal_content_repository_impl.dart';
import 'package:memorialkeeper/src/features/legal/domain/entities/legal_content.dart';
import 'package:memorialkeeper/src/features/legal/domain/usecases/legal_content_use_cases.dart';
import 'package:memorialkeeper/src/features/legal/presentation/providers/legal_content_cubit.dart';
import 'package:memorialkeeper/src/services/storage_service.dart';
import 'package:memorialkeeper/src/utils/utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json(String updatedAt, {String title = 'Title'}) => {
      'updatedAt': updatedAt,
      'locales': {
        'en': {
          'title': title,
          'intro': 'Intro',
          'sections': [
            {'title': 'S1', 'body': 'Body 1'},
          ],
        },
      },
    };

LegalContentModel _model(String updatedAt, {String title = 'Title'}) =>
    LegalContentModel.fromJson(
      LegalDocumentType.privacy,
      _json(updatedAt, title: title),
    );

class _FakeRemote implements LegalContentRemoteDataSource {
  _FakeRemote(this.result);

  /// A model to return, `null` for "not published", or an [Exception].
  final Object? result;

  @override
  Future<LegalContentModel?> fetch(LegalDocumentType type) async {
    final r = result;
    if (r is Exception) throw r;
    return r as LegalContentModel?;
  }
}

class _FakeLocal implements LegalContentLocalDataSource {
  _FakeLocal({required this.bundled, this.cached});

  final LegalContentModel bundled;
  LegalContentModel? cached;

  @override
  Future<LegalContentModel> loadBundled(LegalDocumentType type) async =>
      bundled;

  @override
  LegalContentModel? readCached(LegalDocumentType type) => cached;

  @override
  Future<void> saveCached(LegalContentModel content) async => cached = content;
}

LegalContentCubit _cubit(LegalContentRepositoryImpl repo) => LegalContentCubit(
      type: LegalDocumentType.privacy,
      getLocal: GetLocalLegalContentUseCase(repo),
      refresh: RefreshLegalContentUseCase(repo),
    );

String? _shownTitle(RequestState<LegalContent> state) => switch (state) {
      RequestSuccess(:final data) => data.forLanguage('en').title,
      _ => null,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LegalContentModel', () {
    test('reads a Firestore Timestamp and an ISO string the same way', () {
      final fromIso = _model('2026-12-02T00:00:00Z');
      final fromTimestamp = LegalContentModel.fromJson(
        LegalDocumentType.privacy,
        {
          ..._json('x'),
          'updatedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 2)),
        },
      );
      expect(fromTimestamp.updatedAt, fromIso.updatedAt);
    });

    test('survives a round trip through the cache format', () {
      final model = _model('2026-12-02T00:00:00Z');
      final again = LegalContentModel.fromJson(
        LegalDocumentType.privacy,
        jsonDecode(jsonEncode(model.toJson())) as Map<String, dynamic>,
      );
      expect(again.toEntity(), model.toEntity());
    });

    test('rejects a document with no usable language', () {
      expect(
        () => LegalContentModel.fromJson(
          LegalDocumentType.privacy,
          {'updatedAt': '2026-12-02T00:00:00Z', 'locales': {}},
        ),
        throwsFormatException,
      );
    });

    test('falls back to English for a missing language', () {
      final content = _model('2026-12-02T00:00:00Z').toEntity();
      expect(content.forLanguage('bn').title, 'Title');
    });
  });

  group('bundled legal pages', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.instance.init();
    });

    for (final type in LegalDocumentType.values) {
      test('${type.id}.json loads in English and Bangla', () async {
        final model = await LegalContentLocalDataSourceImpl().loadBundled(type);
        expect(model.locales.keys, containsAll(['en', 'bn']));
        expect(model.locales['bn']!.sections, isNotEmpty);
      });
    }
  });

  group('LegalContentRepositoryImpl.getLocal', () {
    final bundled = _model('2026-12-01T00:00:00Z', title: 'Bundled');

    Future<String> localTitle(LegalContentModel? cached) async {
      final repo = LegalContentRepositoryImpl(
        local: _FakeLocal(bundled: bundled, cached: cached),
        remote: _FakeRemote(null),
      );
      final result = await repo.getLocal(LegalDocumentType.privacy);
      return result.getOrElse((f) => throw f).forLanguage('en').title;
    }

    test('uses the bundled copy when nothing was downloaded', () async {
      expect(await localTitle(null), 'Bundled');
    });

    test('uses a newer download', () async {
      expect(
        await localTitle(_model('2026-12-05T00:00:00Z', title: 'Cached')),
        'Cached',
      );
    });

    test('uses the bundled copy when an app update shipped newer text',
        () async {
      expect(
        await localTitle(_model('2026-11-01T00:00:00Z', title: 'Cached')),
        'Bundled',
      );
    });
  });

  group('LegalContentCubit', () {
    final local = _model('2026-12-01T00:00:00Z', title: 'Local');

    Future<List<String?>> titlesShown(Object? remote) async {
      final localSource = _FakeLocal(bundled: local);
      final cubit = _cubit(LegalContentRepositoryImpl(
        local: localSource,
        remote: _FakeRemote(remote),
      ));
      final shown = <String?>[];
      final sub = cubit.stream.listen((s) => shown.add(_shownTitle(s)));
      await cubit.load();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      await cubit.close();
      return shown.whereType<String>().toList();
    }

    test('shows the local copy, then the newer published one', () async {
      expect(
        await titlesShown(_model('2026-12-03T00:00:00Z', title: 'Remote')),
        ['Local', 'Remote'],
      );
    });

    test('keeps the local copy when offline', () async {
      expect(await titlesShown(Exception('offline')), ['Local']);
    });

    test('keeps the local copy when nothing is published', () async {
      expect(await titlesShown(null), ['Local']);
    });

    test('ignores a published copy that is older than the local one', () async {
      expect(
        await titlesShown(_model('2026-11-01T00:00:00Z', title: 'Old')),
        ['Local'],
      );
    });
  });
}
