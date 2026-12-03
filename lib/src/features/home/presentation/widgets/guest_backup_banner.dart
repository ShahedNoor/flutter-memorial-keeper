import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';

/// Signed in, with memorials on this device that no account has backed up
/// (made as a guest, kept local, or sign-in happened offline).
class GuestBackupBanner extends StatelessWidget {
  const GuestBackupBanner({
    super.key,
    required this.count,
    required this.onBackUp,
  });

  final int count;
  final VoidCallback onBackUp;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;

    return Container(
      padding: EdgeInsets.fromLTRB(14.w, 10.h, 6.w, 10.h),
      decoration: BoxDecoration(
        color: cs.secondaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16.r),
      ),
      child: Row(
        children: [
          AppIcon(
            icon: HugeIcons.strokeRoundedCloudUpload,
            size: 20.sp,
            color: cs.onSecondaryContainer,
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              'backup.banner'.plural(count),
              style: tt.bodySmall?.copyWith(color: cs.onSecondaryContainer),
            ),
          ),
          TextButton(
            onPressed: onBackUp,
            child: Text('backup.banner_action'.tr()),
          ),
        ],
      ),
    );
  }
}
