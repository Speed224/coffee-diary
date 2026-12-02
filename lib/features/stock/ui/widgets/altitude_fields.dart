import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/stock/altitude.dart';
import '../../../../core/ui/field_pair.dart';
import '../../../../core/ui/number_field.dart';
import '../../../../core/utils/numbers.dart';

/// The typed text of the coffee's altitude ("Altitude" and "Up to").
class AltitudeController {
  /// Starts from [altitude] (a single value fills only the first field).
  AltitudeController([Altitude? altitude])
    : from = TextEditingController(),
      to = TextEditingController() {
    value = altitude;
  }

  /// The lower value, or the only one, in metres.
  final TextEditingController from;

  /// The optional upper value in metres.
  final TextEditingController to;

  static int? _metres(TextEditingController c) => parseDecimal(c.text)?.round();

  /// What is typed, or null when both fields are empty.
  Altitude? get value => Altitude.typed(_metres(from), _metres(to));

  /// Writes [altitude] into the fields.
  set value(Altitude? altitude) {
    from.text = altitude == null ? '' : '${altitude.minM}';
    to.text = altitude == null || altitude.single ? '' : '${altitude.maxM}';
  }

  /// Frees the text controllers.
  void dispose() {
    from.dispose();
    to.dispose();
  }
}

/// "Altitude" and "Up to" side by side, whole metres within the limits of
/// [checkAltitude]; an empty "Up to" is a single value (ADR-0042).
class AltitudeFields extends StatelessWidget {
  /// Edits [controller].
  const AltitudeFields({required this.controller, super.key});

  /// Holds the text.
  final AltitudeController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    NumberField field(
      String label,
      TextEditingController c, [
      String? Function(String)? extra,
    ]) => NumberField(
      label: label,
      controller: c,
      min: minAltitudeM,
      max: maxAltitudeM,
      suffixText: l10n.unitMetresSuffix,
      extraValidator: extra,
    );
    return FieldPair(
      field(l10n.fieldAltitude, controller.from),
      field(l10n.fieldAltitudeTo, controller.to, (text) {
        final from = parseDecimal(controller.from.text);
        final to = parseDecimal(text);
        return from != null && to != null && to < from
            ? l10n.validationAltitudeOrder
            : null;
      }),
    );
  }
}
