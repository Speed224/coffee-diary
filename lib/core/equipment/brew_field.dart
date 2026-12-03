import 'package:drift/drift.dart';

import '../db/csv_list_converter.dart';

/// How a [BrewField] is entered.
enum BrewInput {
  /// A weight in grams.
  grams,

  /// A temperature in whole degrees Celsius.
  celsius,

  /// A grinder picked from the user's grinders.
  grinder,

  /// Free text.
  text,

  /// A timer phase rather than a value.
  timer,
}

/// A value or timer phase a brew method can show (ADR-0011).
///
/// The ranges here are the single source of form and repository limits.
enum BrewField {
  /// Coffee dose; always recorded because stock depends on it.
  dose(BrewInput.grams, min: 1, max: 1000, decimals: 1, alwaysOn: true),

  /// Water in grams.
  water(BrewInput.grams, min: 1, max: 10000, decimals: 1),

  /// Yield (the beverage, UI "Coffee in cup") in grams.
  beverage(BrewInput.grams, min: 1, max: 10000, decimals: 1),

  /// Water temperature in whole degrees Celsius.
  temperature(BrewInput.celsius, min: 0, max: 100),

  /// The grinder.
  grinder(BrewInput.grinder),

  /// Free-text grind setting.
  grindSetting(BrewInput.text),

  /// Timer phase: bloom.
  bloom(BrewInput.timer),

  /// Timer phase: pours.
  pours(BrewInput.timer);

  const BrewField(
    this.input, {
    this.min,
    this.max,
    this.decimals = 0,
    this.alwaysOn = false,
  });

  /// How the field is entered.
  final BrewInput input;

  /// Smallest valid value, for numeric fields.
  final num? min;

  /// Largest valid value, for numeric fields.
  final num? max;

  /// Decimal digits accepted.
  final int decimals;

  /// True when every method has the field and it cannot be turned off.
  final bool alwaysOn;

  /// The fields every method has and cannot turn off.
  static final Set<BrewField> alwaysOnFields = Set.unmodifiable({
    for (final f in values)
      if (f.alwaysOn) f,
  });

  /// Whether the field is a timer phase.
  bool get isTimer => input == BrewInput.timer;

  /// Whether the field holds a number (grams or Celsius) with a range.
  bool get isNumeric => input == BrewInput.grams || input == BrewInput.celsius;
}

/// What the ratio is computed from.
enum RatioBasis {
  /// Water divided by dose.
  water(BrewField.water),

  /// Yield divided by dose.
  beverage(BrewField.beverage);

  const RatioBasis(this.field);

  /// The field used as numerator.
  final BrewField field;
}

/// The basis to use for [fields]: [preferred] if its field is shown,
/// otherwise the other basis if shown, otherwise [preferred].
RatioBasis effectiveRatioBasis(Set<BrewField> fields, RatioBasis preferred) {
  if (fields.contains(preferred.field)) return preferred;
  for (final basis in RatioBasis.values) {
    if (fields.contains(basis.field)) return basis;
  }
  return preferred;
}

/// Stores a set of [BrewField] as names in enum order (ADR-0011).
///
/// The JSON form is a `List<Object?>` because `jsonDecode` yields
/// `List<dynamic>`. Unknown names are dropped when reading.
class BrewFieldSetConverter extends TypeConverter<Set<BrewField>, String>
    with JsonTypeConverter2<Set<BrewField>, String, List<Object?>> {
  /// Creates the converter.
  const BrewFieldSetConverter();

  static const CsvListCodec<BrewField> _codec = CsvListCodec<BrewField>(
    parse: _parse,
    format: _name,
    toJsonItem: _name,
  );

  static BrewField? _parse(Object? item) =>
      item is String ? BrewField.values.asNameMap()[item] : null;

  static String _name(BrewField f) => f.name;

  /// Enum order, no duplicates.
  static List<BrewField> _ordered(Iterable<BrewField> fields) {
    final wanted = fields.toSet();
    return [
      for (final f in BrewField.values)
        if (wanted.contains(f)) f,
    ];
  }

  @override
  Set<BrewField> fromSql(String fromDb) =>
      _ordered(_codec.fromSql(fromDb)).toSet();

  @override
  String toSql(Set<BrewField> value) => _codec.toSql(_ordered(value));

  @override
  Set<BrewField> fromJson(List<Object?> json) =>
      _ordered(_codec.fromJson(json)).toSet();

  @override
  List<Object?> toJson(Set<BrewField> value) => _codec.toJson(_ordered(value));
}
