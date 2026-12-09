import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/stock/lot_rules.dart';
import '../../../../core/stock/stock_math.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/number_field.dart';
import '../../../../core/ui/safe_bottom.dart';
import '../../../../core/ui/theme.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/numbers.dart';

/// What the remove-grams sheet returns: the bag, the grams and the trimmed
/// reason (null when blank).
typedef RemoveGramsInput = ({String lotId, double grams, String? reason});

/// Asks how many grams to take out of a bag (R17). Pure UI: no data access.
///
/// With several [bags] a choice comes first; [initialLotId] starts selected.
/// Returns null when dismissed (nothing to write). More than what is left is
/// allowed, with a warning.
Future<RemoveGramsInput?> showRemoveGramsSheet(
  BuildContext context, {
  required List<LotStock> bags,
  required String initialLotId,
}) => showSafeSheet<RemoveGramsInput>(
  context: context,
  showDragHandle: true,
  builder: (_) => _RemoveGramsSheet(bags: bags, initialLotId: initialLotId),
);

class _RemoveGramsSheet extends StatefulWidget {
  const _RemoveGramsSheet({required this.bags, required this.initialLotId});

  final List<LotStock> bags;
  final String initialLotId;

  @override
  State<_RemoveGramsSheet> createState() => _RemoveGramsSheetState();
}

class _RemoveGramsSheetState extends State<_RemoveGramsSheet> {
  final _form = GlobalKey<FormState>();
  final _grams = TextEditingController();
  final _reason = TextEditingController();
  late String _lotId = widget.initialLotId;

  @override
  void initState() {
    super.initState();
    _grams.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _grams.dispose();
    _reason.dispose();
    super.dispose();
  }

  LotStock get _bag => widget.bags.firstWhere(
    (b) => b.lot.id == _lotId,
    orElse: () => widget.bags.first,
  );

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final grams = parseDecimal(_grams.text);
    if (grams == null) return;
    final reason = _reason.text.trim();
    Navigator.of(context).pop((
      lotId: _bag.lot.id,
      grams: grams,
      reason: reason.isEmpty ? null : reason,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final bag = _bag;
    final left = bag.remainingGrams;
    final typed = parseDecimal(_grams.text);
    final over = typed != null && typed > left;
    final helperStyle = theme.textTheme.bodySmall?.copyWith(
      color: over
          ? AppTheme.colorsOf(context).warning
          : theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The button below stays put while the fields scroll, so it is
        // visible with the keyboard up and at large text.
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.edgeSafe),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Spacing.m,
                children: [
                  Text(l10n.lotRemoveGrams, style: theme.textTheme.titleLarge),
                  if (widget.bags.length > 1) _bagChoice(context, locale),
                  NumberField(
                    label: l10n.lotRemoveGramsField,
                    controller: _grams,
                    decimals: 1,
                    min: 0.1,
                    max: 100000,
                    required: true,
                    suffixText: l10n.unitGramsSuffix,
                    helperText: over
                        ? l10n.lotRemoveMoreThanLeft(
                            formatFieldDecimal(locale, left < 0 ? 0 : left),
                          )
                        : left == left.roundToDouble()
                        ? l10n.stockRemaining(
                            formatFieldDecimal(locale, left),
                            bag.lot.weightGrams,
                          )
                        : l10n.unitGramsDecimal(left),
                    helperStyle: helperStyle,
                    autofocus: true,
                  ),
                  TextFormField(
                    controller: _reason,
                    maxLength: maxWithdrawalReasonLength,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: l10n.lotRemoveReason,
                      hintText: l10n.lotRemoveReasonHint,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        HandedActionArea(
          child: FilledButton(
            onPressed: _submit,
            child: Text(l10n.lotRemoveAction),
          ),
        ),
      ],
    );
  }

  Widget _bagChoice(BuildContext context, String locale) {
    final l10n = context.l10n;
    final format = DateFormat.yMMMd(locale);
    String name(int i, LotStock b) {
      final date = b.lot.roastDate ?? b.lot.purchaseDate;
      return date == null ? l10n.lotBagChoice(i + 1) : format.format(date);
    }

    return Wrap(
      spacing: Spacing.s,
      runSpacing: Spacing.s,
      children: [
        for (final (i, b) in widget.bags.indexed)
          ChoiceChip(
            label: Text(
              '${name(i, b)} · '
              '${l10n.stockRemaining(formatFieldDecimal(locale, b.remainingGrams), b.lot.weightGrams)}',
            ),
            selected: b.lot.id == _lotId,
            onSelected: (_) => setState(() => _lotId = b.lot.id),
          ),
      ],
    );
  }
}
