import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/number_field.dart';
import '../ui/tokens.dart';
import '../utils/numbers.dart';
import 'brew_timing.dart';
import 'pour_grams.dart';

/// One grams field of a pour list; the key keeps it while others go.
class PourGramsEntry {
  PourGramsEntry._(String text) : text = TextEditingController(text: text);

  /// The typed grams.
  final TextEditingController text;

  /// Identity for keyed rows (remove, reorder).
  final Key key = UniqueKey();
}

/// Holds the typed grams of the bloom water and of each pour, in order
/// (ADR-0047): the brew form beside the timer (the list grows with the pours
/// and never shrinks on Undo) and the recipe form's plan (add, remove,
/// reorder). Notifies on every change.
class PourGramsController extends ChangeNotifier {
  /// Creates the controller; [locale] formats loaded numbers.
  PourGramsController({required this.locale}) {
    bloom.addListener(notifyListeners);
  }

  /// Locale used to format loaded numbers (e.g. `it` writes `40,5`).
  final String locale;

  /// The bloom water's grams.
  final TextEditingController bloom = TextEditingController();

  final List<PourGramsEntry> _entries = [];

  /// The pour entries in order.
  List<PourGramsEntry> get entries => List.unmodifiable(_entries);

  String _format(double? g) =>
      g == null ? '' : NumberFormat('0.#', locale).format(g);

  PourGramsEntry _newEntry(double? grams) =>
      PourGramsEntry._(_format(grams))..text.addListener(notifyListeners);

  /// The entry of pour [i] (0-based), created empty when missing.
  PourGramsEntry entry(int i) {
    while (_entries.length <= i) {
      _entries.add(_newEntry(null));
    }
    return _entries[i];
  }

  /// Adds an empty pour at the end.
  void add() {
    _entries.add(_newEntry(null));
    notifyListeners();
  }

  /// Removes pour [i]; its controller is disposed after the next frame (the
  /// field is still mounted until then).
  void removeAt(int i) {
    final gone = _entries.removeAt(i);
    WidgetsBinding.instance.addPostFrameCallback((_) => gone.text.dispose());
    notifyListeners();
  }

  /// Moves pour [from] so that it ends at index [to].
  void move(int from, int to) {
    _entries.insert(to, _entries.removeAt(from));
    notifyListeners();
  }

  /// Whether no grams are typed anywhere.
  bool get isBlank =>
      bloom.text.trim().isEmpty &&
      _entries.every((e) => e.text.text.trim().isEmpty);

  /// The typed bloom grams; unparsable or empty is null.
  double? get bloomGrams => parseDecimal(bloom.text);

  /// The typed grams of the first [count] pours (null when empty).
  List<double?> gramsOf(int count) => [
    for (var i = 0; i < count; i++)
      i < _entries.length ? parseDecimal(_entries[i].text.text) : null,
  ];

  /// Shows [bloomGrams] and [pours] (replacing every entry), notifies once.
  void _fill(double? bloomGrams, List<double?> pours) {
    for (final e in _entries) {
      final c = e.text;
      WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
    }
    _entries
      ..clear()
      ..addAll(pours.map(_newEntry));
    bloom
      ..removeListener(notifyListeners)
      ..text = _format(bloomGrams)
      ..addListener(notifyListeners);
    notifyListeners();
  }

  /// Shows the grams of [t] (stored or edited times).
  void load(BrewTiming t) =>
      _fill(t.bloomPourGrams, [for (final p in t.pours) p.grams]);

  /// Shows a recipe's [plan].
  void loadPlan(PourPlan plan) => _fill(plan.bloomGrams, plan.pours);

  /// [t] with the typed grams: the bloom's when [t] has a bloom, each pour's
  /// by order.
  BrewTiming applyTo(BrewTiming t) => t.withGrams(
    bloom: t.bloomEndMs == null ? null : bloomGrams,
    pours: gramsOf(t.pours.length),
  );

  /// The typed plan; empty pour fields are left out.
  PourPlan toPlan() => PourPlan(
    bloomGrams: bloomGrams,
    pours: [for (final e in _entries) ?parseDecimal(e.text.text)],
  );

  @override
  void dispose() {
    bloom.dispose();
    for (final e in _entries) {
      e.text.dispose();
    }
    super.dispose();
  }
}

/// The grams field of one pour or of the bloom water: 0–5000 g, one
/// decimal (the [checkPourGrams] limits).
class PourGramsField extends StatelessWidget {
  /// Creates the field; [label] defaults to "Grams".
  const PourGramsField({required this.controller, this.label, super.key});

  /// Holds the typed grams.
  final TextEditingController controller;

  /// Field label.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return NumberField(
      label: label ?? l10n.pourGramsLabel,
      controller: controller,
      decimals: pourGramsDecimals,
      min: 0,
      max: maxPourGrams,
      suffixText: l10n.unitGramsSuffix,
    );
  }
}

/// One row of a pours block on the brew form: what happened (label, then
/// the time and split under it, wrapping on narrow screens) and a
/// [PourGramsField] at the end.
class PourGramsRow extends StatelessWidget {
  /// Creates the row.
  const PourGramsRow({
    required this.label,
    required this.time,
    required this.controller,
    this.split,
    this.icon,
    this.tint,
    super.key,
  });

  /// Row label: "Blooming" or the pour number.
  final String label;

  /// The time or interval, formatted.
  final String time;

  /// Text after the time; omitted when null.
  final String? split;

  /// Optional leading icon.
  final IconData? icon;

  /// Color of icon and label.
  final Color? tint;

  /// Holds the typed grams.
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return Row(
      spacing: Spacing.s,
      children: [
        if (icon != null) Icon(icon, size: 20, color: tint),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: text.bodyLarge?.copyWith(color: tint)),
              Text(
                [time, ?split].join(' · '),
                style: text.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          width: Sizes.pourGramsField,
          child: PourGramsField(controller: controller),
        ),
      ],
    );
  }
}
