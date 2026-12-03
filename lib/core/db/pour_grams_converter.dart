import 'dart:convert';

import 'package:drift/drift.dart';

/// Stores a recipe's planned pour grams as a JSON array of numbers in pour
/// order (ADR-0047); the column is nullable (null = no plan).
///
/// SQL and export share one form. Reading drops items that are not numbers
/// and reads an empty or broken text as none.
class PourGramsConverter extends TypeConverter<List<double>, String>
    with JsonTypeConverter2<List<double>, String, List<Object?>> {
  /// Creates the converter.
  const PourGramsConverter();

  @override
  List<double> fromSql(String fromDb) {
    if (fromDb.isEmpty) return [];
    try {
      final decoded = jsonDecode(fromDb);
      return decoded is List ? fromJson(decoded) : [];
    } on FormatException {
      return [];
    }
  }

  @override
  String toSql(List<double> value) => jsonEncode(toJson(value));

  @override
  List<double> fromJson(List<Object?> json) => [
    for (final item in json)
      if (item is num) item.toDouble(),
  ];

  @override
  List<Object?> toJson(List<double> value) => [...value];
}
