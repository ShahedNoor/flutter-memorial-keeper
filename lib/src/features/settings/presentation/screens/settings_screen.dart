import 'dart:io';
import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../auth/presentation/providers/session_bloc.dart';
import '../../../auth/domain/entities/user.dart';
import '../../../dua/presentation/providers/dua_cubit.dart';

import '../../../auth/presentation/widgets/auth_bottom_sheet.dart';
import '../../../auth/presentation/widgets/user_profile_sheet.dart';
import '../../../memorials/presentation/providers/memorial_bloc.dart';
import '../providers/delete_account_cubit.dart';
import '../providers/theme_mode_cubit.dart';
import '../widgets/delete_account_sheet.dart';
import '../widgets/export_format_sheet.dart';

/// Settings tab, grouped by what people look for:
///   account card → appearance & language → data & backup → about → account.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const String _appName = 'Memorial Keeper';

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionBloc>().state;
    final user = session.userOrNull;
    final cs = context.colors;
    final tt = context.textTheme;
    final currentLangCode = context.locale.languageCode;
    final themeMode = context.watch<ThemeModeCubit>().state;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Text(
          'settings.title'.tr(),
          style: tt.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: cs.onSurface,
          ),
        ),
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: cs.surface,
      ),
      body: Center(
        child: ConstrainedBox(
          // Keeps the list readable on wide desktop windows.
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 32.h),
            children: [
              _AccountCard(user: user),
              if (user == null) ...[
                SizedBox(height: 12.h),
                AppButton(
                  label: 'settings.sign_in_btn'.tr(),
                  variant: ButtonVariant.primary,
                  onPressed: () => AuthBottomSheet.show(context),
                ),
              ],

              // ── Appearance & language ──────────────────────────────────
              _SectionLabel('settings.section_appearance'.tr()),
              _SettingsGroup(
                children: [
                  _ThemeModeTile(
                    mode: themeMode,
                    onChanged: (mode) =>
                        context.read<ThemeModeCubit>().setThemeMode(mode),
                  ),
                  _SettingsTile(
                    icon: HugeIcons.strokeRoundedGlobe02,
                    title: 'settings.language_title'.tr(),
                    subtitle: currentLangCode == 'bn'
                        ? 'বাংলা (Bengali)'
                        : 'English',
                    trailingText: currentLangCode == 'bn' ? 'বাংলা' : 'EN',
                    onTap: () => _showLanguageBottomSheet(context),
                  ),
                ],
              ),

              // ── Data & backup ──────────────────────────────────────────
              _SectionLabel('settings.data_backup'.tr()),
              _SettingsGroup(
                children: [
                  _SettingsTile(
                    icon: HugeIcons.strokeRoundedCloudUpload,
                    title: 'settings.export_title'.tr(),
                    subtitle: 'settings.export_desc'.tr(),
                    onTap: () => ExportFormatSheet.show(context),
                  ),
                  _SettingsTile(
                    icon: HugeIcons.strokeRoundedCloudDownload,
                    title: 'settings.restore_title'.tr(),
                    subtitle: 'settings.restore_desc'.tr(),
                    onTap: () => _handleRestore(context),
                  ),
                ],
              ),

              // ── About ──────────────────────────────────────────────────
              _SectionLabel('settings.section_about'.tr()),
              _SettingsGroup(
                children: [
                  _SettingsTile(
                    icon: HugeIcons.strokeRoundedInformationCircle,
                    title: 'settings.about_title'.tr(),
                    subtitleWidget: const _VersionText(),
                    onTap: () => _showAbout(context),
                  ),
                  _SettingsTile(
                    icon: HugeIcons.strokeRoundedSecurityCheck,
                    title: 'settings.privacy_title'.tr(),
                    subtitle: 'settings.privacy_desc'.tr(),
                    onTap: () => context.push(AppRoutes.privacyPolicy),
                  ),
                  _SettingsTile(
                    icon: HugeIcons.strokeRoundedFile01,
                    title: 'settings.terms_title'.tr(),
                    subtitle: 'settings.terms_desc'.tr(),
                    onTap: () => context.push(AppRoutes.terms),
                  ),
                ],
              ),

              // ── Account (signed in only) ───────────────────────────────
              if (user != null) ...[
                _SectionLabel('settings.section_account'.tr()),
                _SettingsGroup(
                  children: [
                    _SettingsTile(
                      icon: HugeIcons.strokeRoundedUserEdit01,
                      title: 'auth.edit_profile'.tr(),
                      subtitle: 'settings.edit_profile_desc'.tr(),
                      onTap: () => UserProfileSheet.show(context, user),
                    ),
                    _SettingsTile(
                      icon: HugeIcons.strokeRoundedLogout01,
                      title: 'settings.sign_out'.tr(),
                      subtitle: 'settings.sign_out_desc'.tr(),
                      onTap: () => _signOut(context),
                    ),
                    _SettingsTile(
                      icon: HugeIcons.strokeRoundedDelete02,
                      title: 'settings.delete_account'.tr(),
                      subtitle: 'settings.delete_account_desc'.tr(),
                      destructive: true,
                      onTap: () => _deleteAccount(context),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Actions ────────────────────────────────────────────────────────────

  void _signOut(BuildContext context) {
    context.read<SessionBloc>().add(const SessionLogoutRequested());
    showGlobalToast(message: 'settings.signed_out'.tr(), status: 'info');
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final confirmed = await showDeleteAccountSheet(context);
    if (!confirmed || !context.mounted) return;

    final cubit = context.read<DeleteAccountCubit>();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );
    await cubit.deleteAccount();
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // progress dialog

    switch (cubit.state) {
      case RequestSuccess():
        showGlobalToast(
          message: 'settings.account_deleted'.tr(),
          status: 'success',
        );
      case RequestFailure(failure: ReauthenticationRequiredFailure()):
        await _showReauthDialog(context);
      case RequestFailure():
        showGlobalToast(
          message: 'settings.delete_account_failed'.tr(),
          status: 'error',
        );
      case RequestInitial() || RequestLoading():
        break;
    }
    cubit.reset();
  }

  /// Firebase only deletes accounts shortly after sign-in: sign the user out
  /// and open the sign-in sheet so they can come straight back and retry.
  Future<void> _showReauthDialog(BuildContext context) async {
    final signInAgain = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.r)),
        title: Text('settings.reauth_title'.tr()),
        content: Text('settings.reauth_body'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('common.cancel'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('settings.reauth_btn'.tr()),
          ),
        ],
      ),
    );
    if (signInAgain != true || !context.mounted) return;
    context.read<SessionBloc>().add(const SessionLogoutRequested());
    await AuthBottomSheet.show(context);
  }

  Future<void> _showAbout(BuildContext context) async {
    final info = await PackageInfo.fromPlatform();
    if (!context.mounted) return;
    // Our own dialog: Flutter's showAboutDialog always adds a
    // "View licenses" button, and the licenses list is not shown in the app.
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final tt = ctx.textTheme;
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.r)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14.r),
                child: Image.asset(
                  'assets/icons/app_icon.png',
                  width: 64.r,
                  height: 64.r,
                ),
              ),
              SizedBox(height: 12.h),
              Text(
                _appName,
                style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 2.h),
              Text(
                'settings.about_desc'.tr(namedArgs: {'version': info.version}),
                style: tt.bodySmall?.copyWith(
                  color: ctx.colors.onSurfaceVariant,
                ),
              ),
              SizedBox(height: 12.h),
              Text(
                'settings.about_legalese'.tr(),
                textAlign: TextAlign.center,
                style: tt.bodyMedium?.copyWith(height: 1.45),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('settings.ok'.tr()),
            ),
          ],
        );
      },
    );
  }

  void _showLanguageBottomSheet(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;
    final currentCode = context.locale.languageCode;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cs.surface,
      showDragHandle: false,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: cs.outlineVariant,
                      borderRadius: BorderRadius.circular(2.r),
                    ),
                  ),
                ),
                SizedBox(height: 16.h),
                Text(
                  'settings.select_language'.tr(),
                  style: tt.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: cs.onSurface,
                  ),
                ),
                SizedBox(height: 14.h),
                _LanguageOption(
                  title: 'English',
                  subtitle: 'Default language',
                  isSelected: currentCode == 'en',
                  onSelect: () => _changeLanguage(context, 'en'),
                ),
                SizedBox(height: 10.h),
                _LanguageOption(
                  title: 'বাংলা',
                  subtitle: 'Bengali (বাংলা ভাষা)',
                  isSelected: currentCode == 'bn',
                  onSelect: () => _changeLanguage(context, 'bn'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _changeLanguage(BuildContext context, String code) async {
    HapticFeedback.lightImpact();
    Navigator.of(context).pop();

    await context.setLocale(Locale(code));
    await StorageService.instance.setString('app_language', code);

    if (context.mounted) {
      context.read<DuaCubit>().switchLanguage(code);
      showGlobalToast(
        message: 'settings.language_switched'.tr(),
        status: 'success',
      );
    }
  }

  Future<void> _handleRestore(BuildContext context) async {
    final cs = context.colors;
    final tt = context.textTheme;

    showGlobalToast(message: 'settings.restore_opening'.tr(), status: 'info');

    final result = await BackupRestoreService.instance.pickAndRestoreFile();
    if (result == null) return; // user cancelled
    if (!context.mounted) return;

    if (result.errorMessage != null) {
      showGlobalToast(message: result.errorMessage!, status: 'error');
      return;
    }

    // Refresh MemorialBloc so list, search, and directory immediately update
    context.read<MemorialBloc>().add(const LoadMemorials());

    showGlobalToast(
      message: 'settings.restore_toast'.tr(namedArgs: {
        'new': '${result.importedCount}',
        'updated': '${result.updatedCount}',
      }),
      status: 'success',
    );

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.r)),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(6.r),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_circle_outline, color: cs.primary, size: 22.sp),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Text(
                'settings.restore_done_title'.tr(),
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('settings.restore_done_body'.tr(), style: tt.bodyMedium),
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.all(12.r),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12.r),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Column(
                children: [
                  _ResultRow('settings.restore_new'.tr(), '${result.importedCount}', cs.primary),
                  Divider(height: 14.h),
                  _ResultRow('settings.restore_updated'.tr(), '${result.updatedCount}', cs.onSurface),
                  if (result.failedCount > 0) ...[
                    Divider(height: 14.h),
                    _ResultRow('settings.restore_failed'.tr(), '${result.failedCount}', cs.error),
                  ],
                ],
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('settings.ok'.tr()),
          ),
        ],
      ),
    );
  }
}

// ── Building blocks ──────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4.w, 22.h, 4.w, 8.h),
      child: Text(
        text,
        style: context.textTheme.labelSmall?.copyWith(
          color: context.colors.primary,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

/// One rounded card holding related rows separated by thin dividers.
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Material(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16.r),
        side: BorderSide(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 56.w,
                color: cs.outlineVariant.withValues(alpha: 0.6),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.subtitleWidget,
    this.trailingText,
    this.destructive = false,
  });

  final dynamic icon;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final String? trailingText;
  final bool destructive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;
    final accent = destructive ? cs.error : cs.primary;

    return ListTile(
      onTap: onTap,
      contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 2.h),
      leading: _IconBadge(icon: icon, color: accent),
      title: Text(
        title,
        style: tt.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: destructive ? cs.error : cs.onSurface,
        ),
      ),
      subtitle: subtitleWidget ??
          (subtitle == null
              ? null
              : Text(
                  subtitle!,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                )),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null) ...[
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(8.r),
              ),
              child: Text(
                trailingText!,
                style: tt.labelSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: cs.primary,
                ),
              ),
            ),
            SizedBox(width: 6.w),
          ],
          AppIcon(
            icon: HugeIcons.strokeRoundedArrowRight01,
            size: 16.sp,
            color: cs.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon, required this.color});

  final dynamic icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36.r,
      height: 36.r,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Center(child: AppIcon(icon: icon, size: 19.sp, color: color)),
    );
  }
}

/// Theme row with an inline System / Light / Dark switch, so the change is
/// one tap and visible immediately.
class _ThemeModeTile extends StatelessWidget {
  const _ThemeModeTile({required this.mode, required this.onChanged});

  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;
    final icon = switch (mode) {
      ThemeMode.light => HugeIcons.strokeRoundedSun03,
      ThemeMode.dark => HugeIcons.strokeRoundedMoon02,
      ThemeMode.system => HugeIcons.strokeRoundedSmartPhone01,
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 14.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _IconBadge(icon: icon, color: cs.primary),
              SizedBox(width: 16.w),
              Text(
                'settings.theme_title'.tr(),
                style: tt.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          SizedBox(
            width: double.infinity,
            child: AppSegmentedControl<ThemeMode>(
              segments: [
                AppSegment(value: ThemeMode.system, label: 'settings.theme_system'.tr()),
                AppSegment(value: ThemeMode.light, label: 'settings.theme_light'.tr()),
                AppSegment(value: ThemeMode.dark, label: 'settings.theme_dark'.tr()),
              ],
              value: mode,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _VersionText extends StatelessWidget {
  const _VersionText();

  @override
  Widget build(BuildContext context) {
    final style = context.textTheme.bodySmall
        ?.copyWith(color: context.colors.onSurfaceVariant);
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) => Text(
        'settings.about_desc'.tr(namedArgs: {
          'version': snapshot.data?.version ?? '…',
        }),
        style: style,
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onSelect,
  });

  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;

    return Material(
      color: isSelected
          ? cs.primaryContainer.withValues(alpha: 0.5)
          : cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14.r),
        side: BorderSide(
          color: isSelected ? cs.primary : cs.outlineVariant,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onSelect,
        title: Text(
          title,
          style: tt.bodyMedium?.copyWith(
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            color: isSelected ? cs.primary : cs.onSurface,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        trailing: isSelected
            ? Container(
                padding: EdgeInsets.all(4.r),
                decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                child: Icon(Icons.check, size: 16.sp, color: cs.onPrimary),
              )
            : null,
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.user});

  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;
    final user = this.user;

    return Material(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18.r),
        side: BorderSide(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: user != null
            ? () => UserProfileSheet.show(context, user)
            : () => AuthBottomSheet.show(context),
        child: Padding(
          padding: EdgeInsets.all(16.r),
          child: Row(
            children: [
              Container(
                width: 52.r,
                height: 52.r,
                decoration: BoxDecoration(
                  color: user != null ? cs.primary : cs.primaryContainer,
                  shape: BoxShape.circle,
                ),
                clipBehavior: Clip.antiAlias,
                child: _buildAvatar(user, cs),
              ),
              SizedBox(width: 14.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user != null
                          ? ((user.name != null && user.name!.isNotEmpty)
                              ? user.name!
                              : user.email)
                          : 'settings.guest_title'.tr(),
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                    SizedBox(height: 3.h),
                    Text(
                      user != null
                          ? (user.email.isNotEmpty
                              ? user.email
                              : 'settings.cloud_title'.tr())
                          : 'settings.guest_desc'.tr(),
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    if (user != null &&
                        user.dateOfBirth != null &&
                        user.dateOfBirth!.isNotEmpty) ...[
                      SizedBox(height: 3.h),
                      Row(
                        children: [
                          Icon(Icons.cake_outlined, size: 13.sp, color: cs.primary),
                          SizedBox(width: 4.w),
                          Text(
                            user.dateOfBirth!,
                            style: tt.bodySmall?.copyWith(
                              color: cs.primary,
                              fontSize: 11.sp,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              AppIcon(
                icon: HugeIcons.strokeRoundedArrowRight01,
                size: 16.sp,
                color: cs.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(AppUser? user, ColorScheme cs) {
    final fallback = Center(
      child: AppIcon(
        icon: user == null
            ? HugeIcons.strokeRoundedUser
            : HugeIcons.strokeRoundedUserCheck01,
        color: user == null ? cs.primary : cs.onPrimary,
        size: 24.sp,
      ),
    );
    final photoUrl = user?.photoUrl;
    if (photoUrl == null || photoUrl.isEmpty) return fallback;

    if (photoUrl.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl: photoUrl,
        fit: BoxFit.cover,
        placeholder: (_, __) => fallback,
        errorWidget: (_, __, ___) => fallback,
      );
    }
    final localFile = File(photoUrl);
    return localFile.existsSync()
        ? Image.file(localFile, fit: BoxFit.cover)
        : fallback;
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(this.label, this.value, this.valueColor);

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final tt = context.textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(label, style: tt.bodySmall)),
        Text(
          value,
          style: tt.bodySmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
