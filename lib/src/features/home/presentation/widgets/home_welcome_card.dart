import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';

/// First-run home content shown while the user has no memorials yet:
/// what a memorial holds, one call to action, and (signed out) a way to
/// restore an existing cloud backup.
class HomeWelcomeCard extends StatelessWidget {
  const HomeWelcomeCard({
    super.key,
    required this.onAddMemorial,
    this.onRestore,
  });

  final VoidCallback onAddMemorial;

  /// Shown as "Sign in to restore" when non-null (i.e. signed out).
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;

    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 24.h, 20.w, 16.h),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: EdgeInsets.all(14.r),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: AppIcon(
                icon: HugeIcons.strokeRoundedTree01,
                size: 28.sp,
                color: cs.primary,
              ),
            ),
          ),
          SizedBox(height: 14.h),
          Text(
            'home.welcome_title'.tr(),
            textAlign: TextAlign.center,
            style: tt.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: cs.onSurface,
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            'home.welcome_body'.tr(),
            textAlign: TextAlign.center,
            style: tt.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          SizedBox(height: 20.h),
          _Step(
            icon: HugeIcons.strokeRoundedUserEdit01,
            title: 'home.welcome_step_who'.tr(),
          ),
          _Step(
            icon: HugeIcons.strokeRoundedLocation01,
            title: 'home.welcome_step_place'.tr(),
          ),
          _Step(
            icon: HugeIcons.strokeRoundedImage01,
            title: 'home.welcome_step_memories'.tr(),
          ),
          SizedBox(height: 16.h),
          AppButton(
            label: 'home.welcome_add_first'.tr(),
            isFullWidth: true,
            onPressed: onAddMemorial,
            prefixIcon: AppIcon(
              icon: HugeIcons.strokeRoundedAdd01,
              size: 18.sp,
              color: cs.onPrimary,
            ),
          ),
          if (onRestore != null) ...[
            SizedBox(height: 4.h),
            TextButton(
              onPressed: onRestore,
              child: Text(
                'home.welcome_restore'.tr(),
                textAlign: TextAlign.center,
                style: tt.labelMedium?.copyWith(color: cs.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.title});

  /// A HugeIcons glyph, as accepted by [AppIcon].
  final dynamic icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6.h),
      child: Row(
        children: [
          AppIcon(icon: icon, size: 18.sp, color: cs.primary),
          SizedBox(width: 12.w),
          Expanded(
            child: Text(
              title,
              style: tt.bodyMedium?.copyWith(color: cs.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}
