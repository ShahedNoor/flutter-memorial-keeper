import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';

/// In-app privacy policy. The text lives in the translation files
/// (`privacy.*`) so it is available in English and Bangla.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const List<String> _sections = [
    'data',
    'storage',
    'signin',
    'location',
    'sharing',
    'choices',
    'children',
    'contact',
  ];

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: cs.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'privacy.title'.tr(),
          style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            // Comfortable reading width on desktop and tablets.
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 32.h),
              children: [
                Text(
                  'privacy.updated'.tr(),
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
                SizedBox(height: 12.h),
                Text(
                  'privacy.intro'.tr(),
                  style: tt.bodyMedium?.copyWith(height: 1.55),
                ),
                for (final key in _sections) ...[
                  SizedBox(height: 20.h),
                  Text(
                    'privacy.${key}_title'.tr(),
                    style: tt.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: cs.primary,
                    ),
                  ),
                  SizedBox(height: 6.h),
                  Text(
                    'privacy.${key}_body'.tr(),
                    style: tt.bodyMedium?.copyWith(
                      height: 1.55,
                      color: cs.onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
