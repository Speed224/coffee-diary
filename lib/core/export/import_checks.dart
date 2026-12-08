import 'package:drift/drift.dart';

import '../brew/blend.dart';
import '../brew/brew_rules.dart';
import '../catalog/catalog_kind.dart';
import '../catalog/catalog_rules.dart';
import '../db/app_database.dart';
import '../stock/coffee_origins.dart';
import 'export_tables.dart';
import 'import_exception.dart';

/// Checks every decoded row of a plan; throws [ImportException] on the first
/// problem (ADR-0020). Order: duplicate keys and domain rules, then
/// references, then link rules.
///
/// The domain rules are the registry's `check` functions, which call the same
/// pure rule functions the repositories use.
void checkPlanRows(AppDatabase db, Map<String, List<DataClass>> rows) {
  final keys = <String, Set<String>>{};
  for (final table in exportTables) {
    final seen = keys[table.key] = {};
    for (final row in rows[table.key] ?? const <DataClass>[]) {
      final key = table.keyOf(db, row);
      if (!seen.add(key)) {
        throw ImportException(
          ImportProblem.invalidData,
          table: table.key,
          row: key,
        );
      }
      try {
        table.checkRow(row);
      } on ArgumentError {
        throw ImportException(
          ImportProblem.invalidData,
          table: table.key,
          row: key,
        );
      }
    }
  }
  _checkReferences(db, rows, keys);
  _checkLinks(db, rows);
  _checkRecipeMethods(db, rows);
  _checkBlends(rows);
  _checkCoffeeOrigins(rows);
}

/// A coffee's origins have positions 0..n-1 and valid percentages (RB5).
void _checkCoffeeOrigins(Map<String, List<DataClass>> rows) {
  final byCoffee = <String, List<CoffeeOrigin>>{};
  for (final o
      in (rows['coffeeOrigins'] ?? const <DataClass>[]).cast<CoffeeOrigin>()) {
    (byCoffee[o.coffeeId] ??= []).add(o);
  }
  for (final MapEntry(key: coffeeId, value: origins) in byCoffee.entries) {
    origins.sort((a, b) => a.position.compareTo(b.position));
    try {
      for (var i = 0; i < origins.length; i++) {
        if (origins[i].position != i) {
          throw ArgumentError.value(origins[i].position, 'position', 'gap');
        }
      }
      checkOriginPercents([for (final o in origins) o.percent]);
    } on ArgumentError {
      throw ImportException(
        ImportProblem.invalidData,
        table: 'coffeeOrigins',
        row: coffeeId,
      );
    }
  }
}

/// A brew's parts have positions 0..n-1 and agree with its dose: one part
/// takes the dose, a blend's dose is the sum of its parts (ADR-0059).
void _checkBlends(Map<String, List<DataClass>> rows) {
  final partsOf = <String, List<BrewLot>>{};
  for (final part
      in (rows['brewLots'] ?? const <DataClass>[]).cast<BrewLot>()) {
    (partsOf[part.brewId] ??= []).add(part);
  }
  for (final brew in (rows['brews'] ?? const <DataClass>[]).cast<Brew>()) {
    final parts = [...?partsOf[brew.id]]
      ..sort((a, b) => a.position.compareTo(b.position));
    try {
      for (var i = 0; i < parts.length; i++) {
        if (parts[i].position != i) {
          throw ArgumentError.value(parts[i].position, 'position', 'gap');
        }
      }
      final dose = checkBlend([
        for (final p in parts) (lotId: p.lotId, grams: p.grams),
      ], brew.doseGrams);
      final matches = parts.length == 1
          ? (parts.single.grams - brew.doseGrams).abs() < 1e-6
          : (dose - brew.doseGrams).abs() < 1e-6;
      if (!matches) throw ArgumentError.value(brew.doseGrams, 'doseGrams');
    } on ArgumentError {
      throw ImportException(
        ImportProblem.invalidData,
        table: 'brewLots',
        row: brew.id,
      );
    }
  }
}

/// A brew that names a recipe uses the recipe's own method.
void _checkRecipeMethods(AppDatabase db, Map<String, List<DataClass>> rows) {
  final methodOf = {
    for (final r in (rows['recipes'] ?? const <DataClass>[]).cast<Recipe>())
      r.id: r.methodId,
  };
  for (final brew in (rows['brews'] ?? const <DataClass>[]).cast<Brew>()) {
    final recipeId = brew.recipeId;
    if (recipeId == null) continue;
    try {
      checkRecipeMethod(
        recipeId: recipeId,
        recipeMethodId: methodOf[recipeId]!,
        brewMethodId: brew.methodId,
      );
    } on ArgumentError {
      throw ImportException(
        ImportProblem.invalidData,
        table: 'brews',
        row: brew.id,
      );
    }
  }
}

/// Every non-null foreign key resolves to a row in the file.
void _checkReferences(
  AppDatabase db,
  Map<String, List<DataClass>> rows,
  Map<String, Set<String>> keys,
) {
  for (final table in exportTables) {
    final references = exportReferences[table.key];
    if (references == null) continue;
    for (final row in rows[table.key] ?? const <DataClass>[]) {
      final json = table.rowJson(row);
      for (final MapEntry(key: column, value: parent) in references.entries) {
        final value = json[column];
        if (value != null && !keys[parent]!.contains('$value')) {
          throw ImportException(
            ImportProblem.brokenReference,
            table: table.key,
            row: table.keyOf(db, row),
          );
        }
      }
    }
  }
}

/// Links point at catalog items of the allowed kind and respect the
/// single-valued kinds, per parent.
void _checkLinks(AppDatabase db, Map<String, List<DataClass>> rows) {
  for (final table in exportTables) {
    final link = table.link;
    if (link == null) continue;
    final itemColumn = link.itemColumn;
    if (itemColumn == null) continue;
    final itemsKey = exportReferences[table.key]![itemColumn]!;
    // Only catalog links have kind rules; brew parts link to bags.
    if (itemsKey != 'catalogItems') continue;
    final kinds = {
      for (final item in rows[itemsKey]!.cast<CatalogItem>())
        item.id: item.kind,
    };
    final byParent = <String, Map<CatalogKind, List<String>>>{};
    for (final row in rows[table.key] ?? const <DataClass>[]) {
      final json = table.rowJson(row);
      final itemId = '${json[itemColumn]}';
      final kind = kinds[itemId]!;
      if (link.onlyKinds != null && !link.onlyKinds!.contains(kind)) {
        throw ImportException(
          ImportProblem.invalidData,
          table: table.key,
          row: table.keyOf(db, row),
        );
      }
      final parent = '${json[link.parentColumn]}';
      ((byParent[parent] ??= {})[kind] ??= []).add(itemId);
    }
    for (final MapEntry(key: parent, value: byKind) in byParent.entries) {
      try {
        checkSingleValued(byKind);
      } on ArgumentError {
        throw ImportException(
          ImportProblem.invalidData,
          table: table.key,
          row: parent,
        );
      }
    }
  }
}
