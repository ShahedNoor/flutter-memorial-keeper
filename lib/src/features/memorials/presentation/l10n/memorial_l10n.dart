import 'package:easy_localization/easy_localization.dart';

import '../../domain/entities/memorial.dart';

/// Localized display helpers for [Memorial].
///
/// The domain entity stays pure Dart (no easy_localization), so anything the
/// UI shows in the user's language is resolved here instead.

const _knownRelationships = {
  'father',
  'mother',
  'grandfather_paternal',
  'grandmother_paternal',
  'grandfather_maternal',
  'grandmother_maternal',
  'spouse',
  'brother',
  'sister',
  'son',
  'daughter',
  'uncle',
  'aunt',
  'friends',
  'teachers',
  'elders',
  'neighbors',
  'colleagues',
  'other',
};

/// Translated label for a relationship key (e.g. `father` → "বাবা").
/// [gender] picks husband/wife for `spouse`; omit it for the neutral label.
String relationshipLabel(String key, {String? gender}) {
  final k = key.toLowerCase();
  if (k == 'spouse' && gender != null) {
    return (gender == 'female' ? 'relationship.wife' : 'relationship.husband')
        .tr();
  }
  return _knownRelationships.contains(k) ? 'relationship.$k'.tr() : key;
}

/// Short localized month name, 1-based (1 → "Jan" / "জানু").
String localizedMonth(int month) => 'memorial.month_$month'.tr();

extension MemorialL10n on Memorial {
  /// Custom title if the user set one, otherwise the translated relationship.
  String get localizedRelationship {
    final custom = customRelation?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return relationshipLabel(relationship, gender: gender);
  }

  String get localizedGender =>
      (gender == 'female' ? 'memorial.female' : 'memorial.male').tr();

  String get localizedCategory => (category == 'family'
          ? 'memorial.category_family'
          : 'memorial.category_others')
      .tr();
}
