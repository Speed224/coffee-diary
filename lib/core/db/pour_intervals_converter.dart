import 'dart:convert';

import 'package:drift/drift.dart';

import '../brew/pour_interval.dart';

/// Stores the pours of a brew as JSON text, sorted by start (ADR-0044).
///
/// SQL and export share one form: a list of
/// `{"startMs": int, "endMs": int?, "grams": num?}` (`[]` = none); `grams` is
/// the water of that pour and is left out when unknown (ADR-0047). Reading
/// drops items without an int `startMs`, reads an empty or broken text as
/// none, and sorts.
class PourIntervalsConverter extends TypeConverter<List<PourInterval>, String>
    with JsonTypeConverter2<List<PourInterval>, String, List<Object?>> {
  /// Creates the converter.
  const PourIntervalsConverter();

  static List<PourInterval> _sorted(Iterable<PourInterval> pours) =>
      [...pours]..sort((a, b) => a.startMs.compareTo(b.startMs));

  @override
  List<PourInterval> fromSql(String fromDb) {
    if (fromDb.isEmpty) return [];
    try {
      final decoded = jsonDecode(fromDb);
      return decoded is List ? fromJson(decoded) : [];
    } on FormatException {
      return [];
    }
  }

  @override
  String toSql(List<PourInterval> value) => jsonEncode(toJson(value));

  @override
  List<PourInterval> fromJson(List<Object?> json) =>
      _sorted([for (final item in json) ?PourInterval.fromJson(item)]);

  @override
  List<Object?> toJson(List<PourInterval> value) => [
    for (final p in _sorted(value)) p.toJson(),
  ];
}
