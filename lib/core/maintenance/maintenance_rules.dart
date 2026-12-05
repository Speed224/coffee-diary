import 'package:material_ui/material_ui.dart' show StringCharacters;

/// Longest maintenance name, in characters.
const int maxMaintenanceNameLength = 60;

/// Longest "every N days" interval.
const int maxMaintenanceDays = 3650;

/// Shortest "every N grams" interval (0.1 kg).
const int minMaintenanceGrams = 100;

/// Longest "every N grams" interval (1000 kg).
const int maxMaintenanceGrams = 1000000;

/// Validates a maintenance item and returns it normalised (ADR-0057): the
/// name trimmed (1-60 characters), exactly one interval, days 1-3650, grams
/// 100-1,000,000 in steps of 100, and grams need a [grinderId].
///
/// Throws [ArgumentError] ([RangeError] for an interval out of range). The one
/// rule for the repository, the import and the form.
({String name, int? days, int? grams}) checkMaintenance({
  required String name,
  int? intervalDays,
  int? intervalGrams,
  String? grinderId,
}) {
  final trimmed = name.trim();
  final length = trimmed.characters.length;
  if (length < 1 || length > maxMaintenanceNameLength) {
    throw ArgumentError.value(name, 'name', 'must be 1-60 characters');
  }
  if ((intervalDays == null) == (intervalGrams == null)) {
    throw ArgumentError('exactly one of intervalDays and intervalGrams');
  }
  if (intervalDays != null &&
      (intervalDays < 1 || intervalDays > maxMaintenanceDays)) {
    throw RangeError.range(intervalDays, 1, maxMaintenanceDays, 'intervalDays');
  }
  if (intervalGrams != null) {
    if (intervalGrams < minMaintenanceGrams ||
        intervalGrams > maxMaintenanceGrams) {
      throw RangeError.range(
        intervalGrams,
        minMaintenanceGrams,
        maxMaintenanceGrams,
        'intervalGrams',
      );
    }
    if (intervalGrams % minMaintenanceGrams != 0) {
      throw ArgumentError.value(
        intervalGrams,
        'intervalGrams',
        'must be a multiple of 100',
      );
    }
    if (grinderId == null) {
      throw ArgumentError.notNull('grinderId');
    }
  }
  return (name: trimmed, days: intervalDays, grams: intervalGrams);
}
