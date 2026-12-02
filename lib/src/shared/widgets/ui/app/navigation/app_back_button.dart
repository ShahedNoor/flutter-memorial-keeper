import '../../../../../imports/imports.dart';

/// The app's one back button: a white chevron on a soft dark circle, the
/// same as the memorial profile header. Use it as an AppBar `leading` (or
/// anywhere a back action is needed) so every screen looks the same.
///
/// When [onPressed] is null it pops the current route, or goes home when
/// there is nothing to pop (e.g. a deep link opened straight onto a page).
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  void _handleBack(BuildContext context) {
    if (onPressed != null) {
      onPressed!();
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Standard IconButton metrics (40px circle, 24px icon, 48px tap target).
    // White foreground keeps the hover/press overlay visible on the dark fill.
    return Center(
      child: IconButton(
        tooltip: 'common.back'.tr(),
        onPressed: () => _handleBack(context),
        style: IconButton.styleFrom(
          backgroundColor: Colors.black.withValues(alpha: 0.45),
          foregroundColor: Colors.white,
        ),
        icon: const AppIcon(
          icon: HugeIcons.strokeRoundedArrowLeft01,
          color: Colors.white,
        ),
      ),
    );
  }
}
