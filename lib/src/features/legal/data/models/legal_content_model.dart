import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/legal_content.dart';

/// JSON shape shared by Firestore (`content/<type>`), the bundled asset
/// (`assets/content/legal/<type>.json`) and the on-device cache:
///
/// ```json
/// {
///   "updatedAt": "2026-12-02T00:00:00Z",   // Firestore: a Timestamp
///   "locales": {
///     "en": { "title": "...", "intro": "...",
///             "sections": [ { "title": "...", "body": "..." } ] },
///     "bn": { ... }
///   }
/// }
/// ```
class LegalContentModel {
  const LegalContentModel({
    required this.type,
    required this.updatedAt,
    required this.locales,
  });

  final LegalDocumentType type;
  final DateTime updatedAt;
  final Map<String, LegalDocument> locales;

  /// Throws [FormatException] when required fields are missing, so a broken
  /// document never replaces good text.
  factory LegalContentModel.fromJson(
    LegalDocumentType type,
    Map<String, dynamic> json,
  ) {
    final rawLocales = json['locales'];
    if (rawLocales is! Map) {
      throw const FormatException('Legal content has no "locales" map');
    }

    final locales = <String, LegalDocument>{};
    rawLocales.forEach((code, value) {
      if (value is! Map) return;
      final sections = (value['sections'] as List? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map((s) => LegalSection(
                title: s['title']?.toString() ?? '',
                body: s['body']?.toString() ?? '',
              ))
          .where((s) => s.title.isNotEmpty || s.body.isNotEmpty)
          .toList();
      final title = value['title']?.toString() ?? '';
      if (title.isEmpty && sections.isEmpty) return;
      locales[code.toString()] = LegalDocument(
        title: title,
        intro: value['intro']?.toString() ?? '',
        sections: sections,
      );
    });

    if (locales.isEmpty) {
      throw const FormatException('Legal content has no usable language');
    }

    return LegalContentModel(
      type: type,
      updatedAt: _parseDate(json['updatedAt']),
      locales: locales,
    );
  }

  /// Accepts a Firestore [Timestamp], an ISO-8601 string or epoch millis.
  static DateTime _parseDate(Object? value) {
    if (value is Timestamp) return value.toDate().toUtc();
    if (value is DateTime) return value.toUtc();
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true);
    }
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed.toUtc();
    }
    throw const FormatException('Legal content has no valid "updatedAt"');
  }

  Map<String, dynamic> toJson() => {
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'locales': {
          for (final entry in locales.entries)
            entry.key: {
              'title': entry.value.title,
              'intro': entry.value.intro,
              'sections': [
                for (final s in entry.value.sections)
                  {'title': s.title, 'body': s.body},
              ],
            },
        },
      };

  LegalContent toEntity() =>
      LegalContent(type: type, updatedAt: updatedAt, locales: locales);
}
