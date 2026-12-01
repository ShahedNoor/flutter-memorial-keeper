import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:memorialkeeper/src/imports/core_imports.dart';

import 'features/settings/presentation/providers/theme_mode_cubit.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    Widget current = _buildMaterialApp(context);
    current = AppPlatformScope(
      style: AppPlatformStyle.material,
      child: current,
    );
    return ScreenUtilWrapper(child: current);
  }


  /// Bangla uses the bundled Hind Siliguri font on every platform. Without it,
  /// Windows renders Bengali with a fallback font and the spaces between words
  /// collapse.
  static String? _fontFor(Locale locale) =>
      locale.languageCode == 'bn' ? 'HindSiliguri' : null;

  Widget _buildMaterialApp(BuildContext context) {
    final fontFamily = _fontFor(context.locale);
    final themeMode = context.watch<ThemeModeCubit>().state;

    return MaterialApp.router(
      title: 'Memorial Keeper',
      debugShowCheckedModeBanner: false,
      theme: buildLightTheme(primaryColorHex: '#0D5C46', fontFamily: fontFamily),
      darkTheme: buildDarkTheme(primaryColorHex: '#10B981', fontFamily: fontFamily),
      themeMode: themeMode,
      routerConfig: appRouter,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      builder: (context, child) {
        Widget current = child!;
        current = SkeletonWrapper(child: current);
        current = SessionListenerWrapper(child: current);
        return current;
      },
    );
  }
}
