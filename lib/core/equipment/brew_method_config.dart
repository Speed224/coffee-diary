import '../db/app_database.dart';
import 'brew_field.dart';
import 'brew_style.dart';
import 'method_icon.dart';

/// Read helpers on a stored method (ADR-0011).
extension BrewMethodConfig on BrewMethod {
  /// Whether this is a seeded built-in method.
  bool get isBuiltIn => builtInKey != null;

  /// Whether the bloom timer phase is on.
  bool get hasBloom => fields.contains(BrewField.bloom);

  /// Whether pours are marked on the timer.
  bool get hasPours => fields.contains(BrewField.pours);

  /// The shown non-timer fields, in enum order.
  List<BrewField> get valueFields => valueFieldsWith(const {});

  /// The shown non-timer fields plus [extra] ones, in enum order.
  List<BrewField> valueFieldsWith(Set<BrewField> extra) => [
    for (final f in BrewField.values)
      if (!f.isTimer && (fields.contains(f) || extra.contains(f))) f,
  ];

  /// The suggestion family; null = none (or an unknown stored value).
  BrewStyle? get style => parseBrewStyle(brewStyle);

  /// The method icon (library or emoji), with a fallback for unknown values.
  MethodIconValue get methodIcon => MethodIconValue.parse(icon);
}
