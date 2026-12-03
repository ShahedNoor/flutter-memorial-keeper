import 'package:flutter_test/flutter_test.dart';
import 'package:memorialkeeper/src/services/local_database_service.dart';

void main() {
  const name = 'Muhammad Shamsul Huda';
  const note =
      'Loving father and guide. Always emphasized honesty, compassion, and prayer.';
  final created = DateTime.parse('2026-11-29T22:33:09.709098');

  bool check({String fullName = name, String? notes = note, DateTime? updated}) =>
      LocalDatabaseService.isLegacySample(
        fullName: fullName,
        notesOrDua: notes,
        createdAt: created,
        updatedAt: updated ?? created,
      );

  test('matches an unedited old sample', () {
    expect(check(), isTrue);
  });

  test('keeps edited samples and real memorials', () {
    expect(check(updated: created.add(const Duration(seconds: 1))), isFalse);
    expect(check(notes: 'My own note'), isFalse);
    expect(check(notes: null), isFalse);
    expect(check(fullName: 'Someone Else'), isFalse);
  });
}
