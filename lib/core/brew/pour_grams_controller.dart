import 'package:material_ui/material_ui.dart';

import '../utils/numbers.dart';
import 'brew_timing.dart';
import 'recipe_plan.dart';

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

  PourGramsEntry _newEntry(double? grams) =>
      PourGramsEntry._(formatFieldDecimal(locale, grams))
        ..text.addListener(notifyListeners);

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
      ..text = formatFieldDecimal(locale, bloomGrams)
      ..addListener(notifyListeners);
    notifyListeners();
  }

  /// Shows the grams of [t] (stored or edited times).
  void load(BrewTiming t) =>
      _fill(t.bloomPourGrams, [for (final p in t.pours) p.grams]);

  /// Shows a recipe's [plan].
  void loadPlan(RecipePlan plan) => _fill(plan.bloomGrams, plan.pourGrams);

  /// Whether the typed grams are exactly [plan]'s: the bloom water and each
  /// pour by order, blanks against missing grams.
  bool sameGramsAs(RecipePlan plan) {
    final pours = plan.pourGrams;
    return bloomGrams == plan.bloomGrams &&
        _entries.length == pours.length &&
        [for (var i = 0; i < pours.length; i++) i]
            .every((i) => parseDecimal(_entries[i].text.text) == pours[i]);
  }

  /// [t] with the typed grams: the bloom's when [t] has a bloom, each pour's
  /// by order.
  BrewTiming applyTo(BrewTiming t) => t.withGrams(
    bloom: t.bloomEndMs == null ? null : bloomGrams,
    pours: gramsOf(t.pours.length),
  );

  /// The typed plan; empty pour fields are left out.
  RecipePlan toPlan() => legacyRecipePlan(bloomGrams, [
    for (final e in _entries) ?parseDecimal(e.text.text),
  ]);

  @override
  void dispose() {
    bloom.dispose();
    for (final e in _entries) {
      e.text.dispose();
    }
    super.dispose();
  }
}
