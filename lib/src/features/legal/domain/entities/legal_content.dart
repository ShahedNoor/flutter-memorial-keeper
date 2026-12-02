import 'package:equatable/equatable.dart';

/// The legal pages the app shows. [id] is the Firestore document id under
/// `content/` and the bundled file name under `assets/content/legal/`.
enum LegalDocumentType {
  privacy,
  terms;

  String get id => name;
}

class LegalSection extends Equatable {
  const LegalSection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  List<Object?> get props => [title, body];
}

/// One language version of a legal page.
class LegalDocument extends Equatable {
  const LegalDocument({
    required this.title,
    required this.intro,
    required this.sections,
  });

  final String title;
  final String intro;
  final List<LegalSection> sections;

  @override
  List<Object?> get props => [title, intro, sections];
}

/// A legal page in every language it is available in.
class LegalContent extends Equatable {
  const LegalContent({
    required this.type,
    required this.updatedAt,
    required this.locales,
  });

  final LegalDocumentType type;
  final DateTime updatedAt;

  /// Language code (`en`, `bn`) → that language's text.
  final Map<String, LegalDocument> locales;

  /// The text for [languageCode], falling back to English, then to any
  /// language present (an admin may publish one language first).
  LegalDocument forLanguage(String languageCode) =>
      locales[languageCode] ?? locales['en'] ?? locales.values.first;

  bool isNewerThan(LegalContent other) => updatedAt.isAfter(other.updatedAt);

  @override
  List<Object?> get props => [type, updatedAt, locales];
}
