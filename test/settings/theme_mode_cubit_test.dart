import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memorialkeeper/src/features/settings/presentation/providers/theme_mode_cubit.dart';
import 'package:memorialkeeper/src/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> initStorage(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    await StorageService.instance.init();
  }

  test('defaults to following the system', () async {
    await initStorage({});
    expect(ThemeModeCubit().state, ThemeMode.system);
  });

  test('restores the saved choice', () async {
    await initStorage({'app_theme_mode': 'dark'});
    expect(ThemeModeCubit().state, ThemeMode.dark);
  });

  test('saves a new choice so it survives a restart', () async {
    await initStorage({});
    final cubit = ThemeModeCubit();

    await cubit.setThemeMode(ThemeMode.light);

    expect(cubit.state, ThemeMode.light);
    expect(StorageService.instance.getString('app_theme_mode'), 'light');
    expect(ThemeModeCubit().state, ThemeMode.light);
  });
}
