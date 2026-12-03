import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';

/// Asks whether [count] memorials made on this device while signed out
/// should join the account that just signed in (only shown when that account
/// already has its own memorials). Returns `true` to back them up, `false`
/// to keep them on this device, `null` when dismissed (asked again later).
Future<bool?> showGuestBackupSheet(BuildContext context, int count) {
  return showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    showDragHandle: false,
    isScrollControlled: true,
    builder: (_) => _GuestBackupModal(count: count),
  );
}

class _GuestBackupModal extends StatelessWidget {
  const _GuestBackupModal({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;

    return SafeArea(
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            margin: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
            padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 22.h),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24.r),
              border:
                  Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 54.r,
                    height: 54.r,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: AppIcon(
                        icon: HugeIcons.strokeRoundedCloudUpload,
                        size: 26.sp,
                        color: cs.primary,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 14.h),
                Text(
                  'backup.guest_title'.plural(count),
                  textAlign: TextAlign.center,
                  style: tt.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
                SizedBox(height: 8.h),
                Text(
                  'backup.guest_body'.tr(),
                  textAlign: TextAlign.center,
                  style: tt.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                SizedBox(height: 20.h),
                AppButton(
                  label: 'backup.guest_back_up'.tr(),
                  isFullWidth: true,
                  onPressed: () => Navigator.pop(context, true),
                ),
                SizedBox(height: 8.h),
                AppButton(
                  label: 'backup.guest_keep_local'.tr(),
                  variant: ButtonVariant.ghost,
                  isFullWidth: true,
                  onPressed: () => Navigator.pop(context, false),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
