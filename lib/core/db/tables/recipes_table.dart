import 'package:drift/drift.dart';

import '../pour_grams_converter.dart';
import 'brew_methods_table.dart';
import 'entity_columns.dart';
import 'grinders_table.dart';

/// A saved set of brew values for a method.
@DataClassName('Recipe')
@TableIndex(name: 'recipes_method', columns: {#methodId})
@TableIndex(name: 'recipes_grinder', columns: {#grinderId})
class Recipes extends Table with EntityColumns {
  /// The method; recipes are deleted with it.
  TextColumn get methodId =>
      text().references(BrewMethods, #id, onDelete: KeyAction.cascade)();

  /// Display name.
  TextColumn get name => text()();

  /// Coffee dose in grams.
  RealColumn get doseGrams => real()();

  /// Water in grams.
  RealColumn get waterGrams => real().nullable()();

  /// Yield (beverage) in grams.
  RealColumn get beverageGrams => real().nullable()();

  /// Water temperature in whole degrees Celsius.
  IntColumn get waterTempC => integer().nullable()();

  /// The grinder; a grinder used by a recipe cannot be deleted.
  TextColumn get grinderId => text().nullable().references(
    Grinders,
    #id,
    onDelete: KeyAction.restrict,
  )();

  /// Free-text grind setting.
  TextColumn get grindSetting => text().nullable()();

  /// Grinder click position (0-999, up to 2 decimals; ADR-0035).
  RealColumn get grindClicks => real().nullable()();

  /// Grinder speed in revolutions per minute (10-5000; ADR-0035).
  IntColumn get grindRpm => integer().nullable()();

  /// Free notes.
  TextColumn get notes => text().nullable()();

  /// Planned grams of the bloom water (ADR-0047).
  RealColumn get bloomPourGrams => real().nullable()();

  /// Planned grams of each pour in order, JSON numbers; null = no plan
  /// (ADR-0047).
  TextColumn get pourGrams =>
      text().map(const PourGramsConverter()).nullable()();
}
