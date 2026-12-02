import 'package:flutter_test/flutter_test.dart';
import 'package:memorialkeeper/src/features/dua/data/datasources/dua_local_datasource.dart';
import 'package:memorialkeeper/src/features/dua/data/datasources/dua_remote_datasource.dart';
import 'package:memorialkeeper/src/features/dua/data/models/dua_model.dart';
import 'package:memorialkeeper/src/features/dua/data/repositories/dua_repository_impl.dart';
import 'package:memorialkeeper/src/features/dua/domain/usecases/get_duas_usecase.dart';
import 'package:memorialkeeper/src/features/dua/presentation/providers/dua_cubit.dart';
import 'package:memorialkeeper/src/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

DuaModel _dua(String id, {int order = 0}) => DuaModel(
      id: id,
      titleEn: id,
      titleBn: '',
      category: 'General',
      arabic: 'arabic',
      transliteration: '',
      translationEn: '',
      translationBn: '',
      reference: '',
      order: order,
    );

class _FakeRemote implements DuaRemoteDataSource {
  _FakeRemote(this.result);

  /// A list to return, or an [Exception] to throw.
  final Object result;

  @override
  Future<List<DuaModel>> fetchDuasFromFirestore() async {
    final r = result;
    if (r is Exception) throw r;
    return r as List<DuaModel>;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService.instance.init();
  });

  Future<(List<List<String>>, DuaLocalDataSourceImpl)> idsShown(
    Object remote,
  ) async {
    final local = DuaLocalDataSourceImpl();
    final repo = DuaRepositoryImpl(
      localDataSource: local,
      remoteDataSource: _FakeRemote(remote),
    );
    final cubit = DuaCubit(
      getLocalDuas: GetLocalDuasUseCase(repo),
      refreshDuas: RefreshDuasUseCase(repo),
    );
    final shown = <List<String>>[];
    final sub = cubit.stream.listen((s) {
      final ids = s.duas.map((d) => d.id).toList();
      if (ids.isNotEmpty && (shown.isEmpty || !_same(shown.last, ids))) {
        shown.add(ids);
      }
    });
    await cubit.loadDuas();
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    await cubit.close();
    return (shown, local);
  }

  test('bundled Duas load from assets/content/duas.json', () async {
    final duas = await DuaLocalDataSourceImpl().loadBundledDuas();
    expect(duas.map((d) => d.id), contains('dua_parents'));
    expect(duas.every((d) => d.arabic.isNotEmpty), isTrue);
  });

  test('shows the bundled Duas first, then the published ones', () async {
    final (shown, local) =
        await idsShown([_dua('b', order: 2), _dua('a', order: 1)]);

    expect(shown.first, contains('dua_parents'));
    expect(shown.last, ['b', 'a']); // the data source sorts; fake doesn't
    expect(local.getCachedDuas().map((d) => d.id), ['a', 'b']);
  });

  test('keeps the bundled Duas when offline', () async {
    final (shown, local) = await idsShown(Exception('offline'));

    expect(shown, hasLength(1));
    expect(shown.single, contains('dua_parents'));
    expect(local.getCachedDuas(), isEmpty);
  });

  test('keeps the bundled Duas when nothing is published yet', () async {
    final (shown, _) = await idsShown(<DuaModel>[]);
    expect(shown, hasLength(1));
  });

  test('a saved download is shown before the bundled Duas', () async {
    await DuaLocalDataSourceImpl().cacheDuas([_dua('saved')]);
    final (shown, _) = await idsShown(Exception('offline'));
    expect(shown, [
      ['saved'],
    ]);
  });
}

bool _same(List<String> a, List<String> b) =>
    a.length == b.length &&
    Iterable.generate(a.length).every((i) => a[i] == b[i]);
