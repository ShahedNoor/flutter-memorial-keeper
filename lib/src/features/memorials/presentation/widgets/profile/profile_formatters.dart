import 'package:easy_localization/easy_localization.dart';
import '../../l10n/memorial_l10n.dart';

/// Formats a DateTime into a readable memorial date string.
String formatMemorialDate(DateTime? dt) {
  if (dt == null) return '';
  return '${dt.day} ${localizedMonth(dt.month)} ${dt.year}';
}

String formatTimeSincePassing(DateTime? dt, int? year) {
  final passingDate = dt ?? (year != null ? DateTime(year, 1, 1) : null);
  if (passingDate == null) return '';

  final now = DateTime.now();
  final difference = now.difference(passingDate);
  final years = (difference.inDays / 365.25).floor();

  if (years >= 1) {
    return (years == 1 ? 'memorial.years_ago_one' : 'memorial.years_ago_other').tr(namedArgs: {'n': '$years'});
  }
  final months = (difference.inDays / 30.4).floor();
  if (months >= 1) {
    return (months == 1 ? 'memorial.months_ago_one' : 'memorial.months_ago_other').tr(namedArgs: {'n': '$months'});
  }
  final days = difference.inDays;
  return (days == 1 ? 'memorial.days_ago_one' : 'memorial.days_ago_other').tr(namedArgs: {'n': '$days'});
}
