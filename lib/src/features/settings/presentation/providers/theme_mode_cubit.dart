import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:memorialkeeper/src/imports/core_imports.dart';

/// Holds the user's appearance choice (system / light / dark) and persists it.
class ThemeModeCubit extends Cubit<ThemeMode> {
  ThemeModeCubit() : super(_read());

  static const String _kThemeModeKey = 'app_theme_mode';

  static ThemeMode _read() {
    return switch (StorageService.instance.getString(_kThemeModeKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == state) return;
    emit(mode);
    await StorageService.instance.setString(_kThemeModeKey, mode.name);
  }
}
