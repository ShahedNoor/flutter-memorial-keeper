import 'package:memorialkeeper/src/imports/core_imports.dart';
import 'package:memorialkeeper/src/imports/packages_imports.dart';

import '../../domain/entities/legal_content.dart';
import '../../domain/repositories/legal_content_repository.dart';
import '../../domain/usecases/legal_content_use_cases.dart';
import '../providers/legal_content_cubit.dart';

/// Privacy Policy or Terms & Conditions. The text comes from Firestore
/// (`content/<type>`) when online, otherwise from the saved or bundled copy.
class LegalContentScreen extends StatelessWidget {
  const LegalContentScreen({super.key, required this.type});

  final LegalDocumentType type;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) {
        final repo = ctx.read<LegalContentRepository>();
        return LegalContentCubit(
          type: type,
          getLocal: GetLocalLegalContentUseCase(repo),
          refresh: RefreshLegalContentUseCase(repo),
        )..load();
      },
      child: _LegalContentView(type: type),
    );
  }
}

class _LegalContentView extends StatelessWidget {
  const _LegalContentView({required this.type});

  final LegalDocumentType type;

  String get _fallbackTitleKey => switch (type) {
        LegalDocumentType.privacy => 'settings.privacy_title',
        LegalDocumentType.terms => 'settings.terms_title',
      };

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;
    final state = context.watch<LegalContentCubit>().state;
    final languageCode = context.locale.languageCode;

    final document = switch (state) {
      RequestSuccess(:final data) => data.forLanguage(languageCode),
      _ => null,
    };

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        backgroundColor: cs.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: const AppBackButton(),
        title: Text(
          document?.title ?? _fallbackTitleKey.tr(),
          style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        top: false,
        child: switch (state) {
          RequestSuccess(:final data) => _LegalBody(
              document: data.forLanguage(languageCode),
              updatedAt: data.updatedAt,
            ),
          RequestFailure() => Center(
              child: Padding(
                padding: EdgeInsets.all(24.w),
                child: Text(
                  'legal.load_failed'.tr(),
                  textAlign: TextAlign.center,
                  style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ),
          RequestInitial() || RequestLoading() => const SizedBox.shrink(),
        },
      ),
    );
  }
}

class _LegalBody extends StatelessWidget {
  const _LegalBody({required this.document, required this.updatedAt});

  final LegalDocument document;
  final DateTime updatedAt;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tt = context.textTheme;
    final locale = context.locale.toString();
    final date = DateFormat.yMMMMd(
      DateFormat.localeExists(locale) ? locale : 'en',
    ).format(updatedAt.toLocal());

    return Center(
      child: ConstrainedBox(
        // Comfortable reading width on desktop and tablets.
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 32.h),
          children: [
            Text(
              'legal.updated'.tr(namedArgs: {'date': date}),
              style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (document.intro.isNotEmpty) ...[
              SizedBox(height: 12.h),
              Text(
                document.intro,
                style: tt.bodyMedium?.copyWith(height: 1.55),
              ),
            ],
            for (final section in document.sections) ...[
              SizedBox(height: 20.h),
              if (section.title.isNotEmpty) ...[
                Text(
                  section.title,
                  style: tt.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: cs.primary,
                  ),
                ),
                SizedBox(height: 6.h),
              ],
              Text(
                section.body,
                style: tt.bodyMedium?.copyWith(
                  height: 1.55,
                  color: cs.onSurface.withValues(alpha: 0.85),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
