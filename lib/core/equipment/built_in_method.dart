import 'brew_field.dart';
import 'brew_style.dart';
import 'method_icon.dart';

/// The built-in brew methods and their defaults (ADR-0011).
///
/// The key is [name]; the enum order is the display order.
enum BuiltInMethod {
  /// Hario V60.
  v60(
    MethodIcon.pourOver,
    {
      BrewField.dose,
      BrewField.water,
      BrewField.beverage,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
      BrewField.bloom,
      BrewField.pours,
    },
    RatioBasis.water,
    BrewStyle.percolation,
  ),

  /// Chemex.
  chemex(
    MethodIcon.pourOver,
    {
      BrewField.dose,
      BrewField.water,
      BrewField.beverage,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
      BrewField.bloom,
      BrewField.pours,
    },
    RatioBasis.water,
    BrewStyle.percolation,
  ),

  /// Espresso.
  espresso(MethodIcon.machine, {
    BrewField.dose,
    BrewField.beverage,
    BrewField.temperature,
    BrewField.grinder,
    BrewField.grindSetting,
  }, RatioBasis.beverage),

  /// AeroPress.
  aeropress(
    MethodIcon.press,
    {
      BrewField.dose,
      BrewField.water,
      BrewField.beverage,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
      BrewField.bloom,
    },
    RatioBasis.water,
    BrewStyle.immersion,
  ),

  /// French press.
  frenchPress(
    MethodIcon.press,
    {
      BrewField.dose,
      BrewField.water,
      BrewField.beverage,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
    },
    RatioBasis.water,
    BrewStyle.immersion,
  ),

  /// Moka pot.
  moka(MethodIcon.kettle, {
    BrewField.dose,
    BrewField.water,
    BrewField.beverage,
    BrewField.grinder,
    BrewField.grindSetting,
  }, RatioBasis.water),

  /// Siphon.
  siphon(MethodIcon.siphon, {
    BrewField.dose,
    BrewField.water,
    BrewField.beverage,
    BrewField.temperature,
    BrewField.grinder,
    BrewField.grindSetting,
  }, RatioBasis.water),

  /// Hoop.
  hoop(
    MethodIcon.drop,
    {
      BrewField.dose,
      BrewField.water,
      BrewField.beverage,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
    },
    RatioBasis.water,
    BrewStyle.percolation,
  ),

  /// Cold brew.
  coldBrew(MethodIcon.cold, {
    BrewField.dose,
    BrewField.water,
    BrewField.beverage,
    BrewField.grinder,
    BrewField.grindSetting,
  }, RatioBasis.water);

  const BuiltInMethod(this.icon, this.fields, this.ratioBasis, [this.style]);

  /// Default icon.
  final MethodIcon icon;

  /// Default fields; always includes dose.
  final Set<BrewField> fields;

  /// Default ratio basis.
  final RatioBasis ratioBasis;

  /// Default suggestion family; null = no suggestions (ADR-0061).
  final BrewStyle? style;
}
