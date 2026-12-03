import 'dart:convert';

import 'package:drift/drift.dart';

import '../brew/recipe_plan.dart';

/// Stores a recipe's plan steps as a JSON array of [RecipeStep.toJson] items
/// (ADR-0049); the column is nullable (null = no plan, an empty list is
/// stored as null by the repository and the import).
///
/// SQL and export share one form. Reading from SQL is tolerant (a broken
/// text or item is dropped, never throws); [fromJson] is strict and throws
/// [FormatException], which import and sync report as invalid data.
class RecipeStepsConverter extends TypeConverter<List<RecipeStep>, String>
    with JsonTypeConverter2<List<RecipeStep>, String, List<Object?>> {
  /// Creates the converter.
  const RecipeStepsConverter();

  @override
  List<RecipeStep> fromSql(String fromDb) {
    if (fromDb.isEmpty) return [];
    try {
      final decoded = jsonDecode(fromDb);
      if (decoded is! List) return [];
      return [for (final item in decoded) ?_tolerant(item)];
    } on FormatException {
      return [];
    }
  }

  RecipeStep? _tolerant(Object? item) {
    try {
      return RecipeStep.fromJson(item);
    } on FormatException {
      return null;
    }
  }

  @override
  String toSql(List<RecipeStep> value) => jsonEncode(toJson(value));

  @override
  List<RecipeStep> fromJson(List<Object?> json) => [
    for (final item in json) RecipeStep.fromJson(item),
  ];

  @override
  List<Object?> toJson(List<RecipeStep> value) => [
    for (final s in value) s.toJson(),
  ];
}
