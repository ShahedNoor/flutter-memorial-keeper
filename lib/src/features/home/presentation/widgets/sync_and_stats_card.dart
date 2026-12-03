import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';

import 'package:memorialkeeper/src/features/auth/presentation/providers/session_bloc.dart';
import 'package:memorialkeeper/src/features/memorials/presentation/providers/memorial_bloc.dart';
import 'settings_backup_sheet.dart';

/// Kahf DNS-style status pill & statistics summary card.
class SyncAndStatsCard extends StatelessWidget {
  const SyncAndStatsCard({
    super.key,
    required this.memorialCount,
    required this.placesCount,
    required this.generationsCount,
    this.onTapMemorials,
    this.onTapPlaces,
    this.onTapGenerations,
  });

  final int memorialCount;
  final int placesCount;
  final int generationsCount;
  final VoidCallback? onTapMemorials;
  final VoidCallback? onTapPlaces;
  final VoidCallback? onTapGenerations;

  @override
  Widget build(BuildContext context) {
    // Access context.locale to ensure immediate rebuild on language change
    final _ = context.locale;
    final theme = context.theme;
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final isSyncing =
        context.select<MemorialBloc, bool>((b) => b.state.isSyncing);
    final signedIn =
        context.select<SessionBloc, bool>((b) => b.state.isAuthenticated);
    final guestCount =
        context.select<MemorialBloc, int>((b) => b.state.guestCount);
    // Signed in, but some memorials here aren't in the account yet: say so
    // and make the whole row the way to back them up.
    final notBackedUp = !isSyncing && signedIn ? guestCount : 0;
    final warning = context.appColors.warning;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        children: [
          // Status Pill (Kahf Protection Active style)
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.vertical(top: Radius.circular(18.r)),
              onTap: notBackedUp > 0
                  ? () => context
                      .read<MemorialBloc>()
                      .add(const GuestBackupAnswered(backUp: true))
                  : () => SettingsBackupSheet.show(context),
              child: Padding(
                padding: EdgeInsets.all(16.r),
                child: Row(
                  children: [
                    Container(
                      width: 28.r,
                      height: 28.r,
                      decoration: BoxDecoration(
                        color: notBackedUp > 0
                            ? warning.withValues(alpha: 0.14)
                            : cs.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: AppIcon(
                          icon: isSyncing
                              ? HugeIcons.strokeRoundedCloudSync
                              : notBackedUp > 0
                                  ? HugeIcons.strokeRoundedCloudUpload
                                  : HugeIcons.strokeRoundedSecurityCheck,
                          size: 16.sp,
                          color: notBackedUp > 0 ? warning : cs.primary,
                        ),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSyncing
                                ? 'Synchronizing Data'
                                : notBackedUp > 0
                                    ? 'backup.not_backed_up'.plural(notBackedUp)
                                    : 'home.sync_card_title'.tr(),
                            style: tt.bodyMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: cs.onSurface,
                            ),
                          ),
                          Text(
                            isSyncing
                                ? 'Connecting local and cloud records...'
                                : notBackedUp > 0
                                    ? 'backup.not_backed_up_hint'.tr()
                                    : 'home.sync_card_subtitle'.tr(),
                            style: tt.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontSize: 11.sp,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding:
                          EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                      decoration: BoxDecoration(
                        color: isSyncing
                            ? cs.primaryContainer.withValues(alpha: 0.7)
                            : notBackedUp > 0
                                ? warning.withValues(alpha: 0.14)
                                : const Color(0xFFD1FAE5),
                        borderRadius: BorderRadius.circular(20.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isSyncing) ...[
                            SizedBox(
                              width: 8.r,
                              height: 8.r,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: cs.primary,
                              ),
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              'Syncing...',
                              style: TextStyle(
                                fontSize: 11.sp,
                                fontWeight: FontWeight.bold,
                                color: cs.primary,
                              ),
                            ),
                          ] else if (notBackedUp > 0) ...[
                            AppIcon(
                              icon: HugeIcons.strokeRoundedCloudUpload,
                              size: 11.sp,
                              color: warning,
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              'backup.back_up_action'.tr(),
                              style: TextStyle(
                                fontSize: 11.sp,
                                fontWeight: FontWeight.bold,
                                color: warning,
                              ),
                            ),
                          ] else ...[
                            Container(
                              width: 6.r,
                              height: 6.r,
                              decoration: const BoxDecoration(
                                color: Color(0xFF059669),
                                shape: BoxShape.circle,
                              ),
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              'home.sync_card_active'.tr(),
                              style: TextStyle(
                                fontSize: 11.sp,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF065F46),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.r),
            child: Divider(color: cs.outlineVariant, height: 1),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 10.h),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem(
                  value: '$memorialCount',
                  label: 'home.stat_memorials'.tr(),
                  cs: cs,
                  tt: tt,
                  onTap: onTapMemorials,
                ),
                Container(
                  height: 30.h,
                  width: 1,
                  color: cs.outlineVariant,
                ),
                _buildStatItem(
                  value: '$placesCount',
                  label: 'home.stat_places'.tr(),
                  cs: cs,
                  tt: tt,
                  onTap: onTapPlaces,
                ),
                Container(
                  height: 30.h,
                  width: 1,
                  color: cs.outlineVariant,
                ),
                _buildStatItem(
                  value: '$generationsCount',
                  label: 'home.stat_generations'.tr(),
                  cs: cs,
                  tt: tt,
                  onTap: onTapGenerations,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({
    required String value,
    required String label,
    required ColorScheme cs,
    required TextTheme tt,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12.r),
          onTap: () {
            if (onTap != null) {
              HapticFeedback.lightImpact();
              onTap();
            }
          },
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 6.h, horizontal: 4.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  textAlign: TextAlign.center,
                  style: tt.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: cs.primary,
                    fontSize: 16.sp,
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontSize: 11.sp,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
