import '../../imports/imports.dart';

/// A wrapper to initialize [ScreenUtil] with design-specific constraints.
class ScreenUtilWrapper extends StatelessWidget {
  final Widget child;
  final Size designSize;
  final bool minTextAdapt;
  final bool splitScreenMode;

  const ScreenUtilWrapper({
    super.key,
    required this.child,
    this.designSize = const Size(360, 690),
    this.minTextAdapt = true,
    this.splitScreenMode = true,
  });

  /// Desktop windows are far wider than the phone design size, so scaling by
  /// width would blow the UI up several times. There, use the window itself as
  /// the design size, which keeps every `.w` / `.h` / `.sp` value at 1:1.
  static bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: _isDesktop ? MediaQuery.sizeOf(context) : designSize,
      minTextAdapt: minTextAdapt,
      splitScreenMode: splitScreenMode,
      builder: (context, _) => child,
    );
  }
}
