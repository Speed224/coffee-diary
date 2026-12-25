import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brews_repository.dart';
import '../../../../core/brew/grind_hints.dart';
import '../../../../core/equipment/brew_field.dart';
import '../../../../core/equipment/brew_values.dart';
import '../../../../core/equipment/brew_values_fields.dart';
import 'grind_hint_chips.dart';

/// The grind hint chips of the brew form (BT39) from the [diary] for
/// [coffeeIds] and the grinder in [values]; null without a coffee, a grinder
/// or history. A tap fills the setting, clicks and RPM of [controller] and
/// calls [onPicked]; [excludeBrewId] is the brew being edited.
Widget? brewGrindHintsField({
  required List<BrewEntry> diary,
  required Set<String> coffeeIds,
  required BrewValues values,
  required BrewValuesController controller,
  required VoidCallback onPicked,
  String? excludeBrewId,
}) {
  final grinderId = values.grinderId;
  if (coffeeIds.isEmpty || grinderId == null) return null;
  final hints = grindHints(
    diary,
    coffeeIds: coffeeIds,
    grinderId: grinderId,
    excludeBrewId: excludeBrewId,
  );
  if (hints.isEmpty) return null;
  return GrindHintChips(
    hints: hints,
    grinder: diary
        .map((e) => e.grinder)
        .where((g) => g?.id == grinderId)
        .firstOrNull,
    values: values,
    onPicked: (h) {
      controller.textOf(BrewField.grindSetting).text = h.setting ?? '';
      controller.grindClicks = h.clicks;
      controller.grindRpm = h.rpm;
      onPicked();
    },
  );
}
