import 'package:drift/drift.dart';

import '../pour_intervals_converter.dart';
import 'brew_methods_table.dart';
import 'entity_columns.dart';
import 'grinders_table.dart';
import 'recipes_table.dart';
import 'waters_table.dart';

/// A brew: method, values and timing; its bags are `BrewLots` (ADR-0009,
/// ADR-0013, ADR-0044, ADR-0059).
@DataClassName('Brew')
@TableIndex(name: 'brews_method', columns: {#methodId})
@TableIndex(name: 'brews_recipe', columns: {#recipeId})
@TableIndex(name: 'brews_grinder', columns: {#grinderId})
@TableIndex(name: 'brews_brewed_at', columns: {#brewedAt})
@TableIndex(name: 'brews_water', columns: {#waterId})
class Brews extends Table with EntityColumns {
  /// The method; a method with brews cannot be deleted.
  TextColumn get methodId =>
      text().references(BrewMethods, #id, onDelete: KeyAction.restrict)();

  /// The recipe it followed; unlinked when the recipe is deleted.
  TextColumn get recipeId =>
      text().nullable().references(Recipes, #id, onDelete: KeyAction.setNull)();

  /// Coffee used, in grams.
  RealColumn get doseGrams => real()();

  /// Water in grams.
  RealColumn get waterGrams => real().nullable()();

  /// Yield (beverage) in grams.
  RealColumn get beverageGrams => real().nullable()();

  /// Total dissolved solids of the cup in percent (0.01-30, <= 2 decimals; v21,
  /// ADR-0058). A measurement, never a recipe value; null = not measured.
  RealColumn get tdsPercent => real().nullable()();

  /// A `CupTaste` name (`sour`, `bitter`, `weak`, `flat`, `good`); null = not
  /// given. Written only by `BrewsRepository.setQuickTaste` (v23, ADR-0061).
  TextColumn get quickTaste => text().nullable()();

  /// Water temperature in whole degrees Celsius.
  IntColumn get waterTempC => integer().nullable()();

  /// The grinder; a grinder used by a brew cannot be deleted.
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

  /// The water used; a water used by a brew cannot be deleted (ADR-0039).
  TextColumn get waterId =>
      text().nullable().references(Waters, #id, onDelete: KeyAction.restrict)();

  /// Total brew time in milliseconds.
  IntColumn get totalTimeMs => integer().nullable()();

  /// When the bloom water stopped, in milliseconds from the start (the bloom
  /// pour runs from 0; ADR-0044).
  IntColumn get bloomPourEndMs => integer().nullable()();

  /// When the bloom ended, in milliseconds from the start.
  IntColumn get bloomEndMs => integer().nullable()();

  /// Grams of the bloom water (ADR-0047); needs a bloom.
  RealColumn get bloomPourGrams => real().nullable()();

  /// The pours as start-end intervals with optional grams, sorted by start
  /// (ADR-0044, ADR-0047).
  TextColumn get pours => text()
      .map(const PourIntervalsConverter())
      .withDefault(const Constant('[]'))();

  /// Free notes.
  TextColumn get notes => text().nullable()();

  /// When the brew was made (UTC).
  DateTimeColumn get brewedAt => dateTime()();
}
