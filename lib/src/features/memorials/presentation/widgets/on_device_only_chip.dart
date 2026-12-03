import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';

import 'package:memorialkeeper/src/features/auth/presentation/providers/session_bloc.dart';
import 'package:memorialkeeper/src/features/memorials/domain/entities/memorial.dart';

/// Small "On this device only" mark for a memorial that isn't in the
/// signed-in account (made while signed out, backup declined or pending).
/// Renders nothing when signed out: then every memorial is on this device,
/// so the mark would only be noise.
class OnDeviceOnlyChip extends StatelessWidget {
  const OnDeviceOnlyChip(
      {super.key, required this.memorial, this.large = false});

  final Memorial memorial;

  /// Profile-header size instead of card size.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final signedIn =
        context.select<SessionBloc, bool>((b) => b.state.isAuthenticated);
    if (!signedIn || !memorial.isOnDeviceOnly) return const SizedBox.shrink();

    final warning = context.appColors.warning;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: (large ? 12 : 6).w,
        vertical: (large ? 5 : 2).h,
      ),
      decoration: BoxDecoration(
        color: warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular((large ? 10 : 6).r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(
            icon: HugeIcons.strokeRoundedSmartPhone01,
            size: (large ? 13 : 11).sp,
            color: warning,
          ),
          SizedBox(width: 4.w),
          Text(
            'backup.on_device_only'.tr(),
            style: context.textTheme.labelSmall?.copyWith(
              color: warning,
              fontWeight: FontWeight.w600,
              fontSize: (large ? 12 : 11).sp,
            ),
          ),
        ],
      ),
    );
  }
}
