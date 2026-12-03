import 'package:material_ui/material_ui.dart';

import '../../../core/brew/pour_grams.dart';
import '../../../core/brew/recipe_plan.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/ui/duration_field.dart';
import '../../../core/utils/durations.dart';
import '../../../core/utils/numbers.dart';

/// A rule of a guided plan that one step breaks; the editor shows it as a
/// line under the row and it blocks Save (the repository's `checkRecipePlan`
/// stays the one rule: these only say which row breaks it).
enum RecipeStepProblem {
  /// A time is blank or unreadable.
  timeRequired,

  /// A water step ends at or before its start.
  endBeforeStart,

  /// A water step starts before the one before it ends.
  overlap,

  /// The step comes after Drawdown ends.
  afterEnd,

  /// A note has no text.
  textRequired,

  /// The grams are not a valid pour amount.
  gramsInvalid,
}

/// The typed fields of one step (ADR-0049); the [key] keeps its row while
/// others go or sort.
class RecipeStepEntry {
  RecipeStepEntry._(
    this.kind, {
    required String locale,
    RecipeStep? from,
    this.lazy = false,
  }) : start = DurationController(initial: _ms(from?.startMs)),
       end = DurationController(initial: _ms(from?.endMs)),
       grams = TextEditingController(
         text: formatFieldDecimal(locale, from?.grams),
       ),
       text = TextEditingController(text: from?.text);

  static Duration? _ms(int? ms) =>
      ms == null ? null : Duration(milliseconds: ms);

  /// What the step is.
  final RecipeStepKind kind;

  /// Start time (water steps and actions; the Blooming start is always 0).
  final DurationController start;

  /// End time (water steps).
  final DurationController end;

  /// Planned grams (water steps).
  final TextEditingController grams;

  /// A note's text.
  final TextEditingController text;

  /// Identity for keyed rows.
  final Key key = UniqueKey();

  /// Created by the grams-only Blooming field, not yet a step of its own.
  final bool lazy;

  /// Whether this is such an empty stand-in (not part of any plan).
  bool get isPlaceholder =>
      lazy &&
      grams.text.trim().isEmpty &&
      start.text.trim().isEmpty &&
      end.text.trim().isEmpty;

  /// Start in ms; the Blooming start is 0; null when blank or unreadable.
  int? get startMs =>
      kind == RecipeStepKind.bloom ? 0 : start.duration?.inMilliseconds;

  /// End in ms; null when blank, unreadable or not a water step.
  int? get endMs => kind.isWater ? end.duration?.inMilliseconds : null;

  /// The typed grams, or null when blank or unreadable.
  double? get gramsValue => parseDecimal(grams.text);

  /// Whether the grams text is blank or a valid pour amount.
  bool get gramsValid {
    if (grams.text.trim().isEmpty) return true;
    final g = gramsValue;
    if (g == null) return false;
    try {
      checkPourGrams(g, 'grams');
      return true;
    } on ArgumentError {
      return false;
    }
  }

  void _dispose() {
    start.dispose();
    end.dispose();
    grams.dispose();
    text.dispose();
  }
}

/// Holds the typed steps of the recipe form (ADR-0049): one list of
/// [RecipeStepEntry] and the "Guided recipe" mode. The grams-only mode shows
/// the Blooming water and the pours; the guided mode shows every step sorted
/// by time. Switching the mode never drops an entry; [toPlan] writes the
/// visible mode. Notifies on every change.
class RecipePlanController extends ChangeNotifier {
  /// Creates the controller; [locale] formats loaded numbers.
  RecipePlanController({required this.locale});

  /// Locale used to format loaded numbers (e.g. `it` writes `40,5`).
  final String locale;

  /// What the method can hold; set by the form before it builds the plan.
  Set<BrewField> fields = const {BrewField.bloom, BrewField.pours};

  final List<RecipeStepEntry> _entries = [];
  bool _guided = false;

  /// Whether the guided mode is on.
  bool get guided => _guided;

  RecipeStepEntry _newEntry(
    RecipeStepKind kind, {
    RecipeStep? from,
    bool lazy = false,
  }) {
    final e = RecipeStepEntry._(kind, locale: locale, from: from, lazy: lazy);
    for (final c in [e.start, e.end, e.grams, e.text]) {
      c.addListener(notifyListeners);
    }
    return e;
  }

  bool _allowed(RecipeStepEntry e) => switch (e.kind) {
    RecipeStepKind.bloom => fields.contains(BrewField.bloom),
    RecipeStepKind.pour => fields.contains(BrewField.pours),
    _ => true,
  };

  /// Shows [plan] (replacing every entry); a plan with times turns the
  /// guided mode on.
  void load(RecipePlan plan) {
    _disposeAll();
    _entries.addAll([for (final s in plan.steps) _newEntry(s.kind, from: s)]);
    _guided = plan.isGuided;
    notifyListeners();
  }

  void _disposeAll() {
    for (final e in _entries) {
      WidgetsBinding.instance.addPostFrameCallback((_) => e._dispose());
    }
    _entries.clear();
  }

  /// The Blooming entry, created empty when missing (the grams-only field
  /// needs a controller to bind).
  RecipeStepEntry bloomEntry() {
    for (final e in _entries) {
      if (e.kind == RecipeStepKind.bloom) return e;
    }
    final e = _newEntry(RecipeStepKind.bloom, lazy: true);
    _entries.add(e);
    return e;
  }

  /// The pours of the grams-only mode, in order.
  List<RecipeStepEntry> get pourEntries => [
    for (final e in _entries)
      if (e.kind == RecipeStepKind.pour && _allowed(e)) e,
  ];

  /// The steps of the guided mode, sorted by time (blank times last, a
  /// Blooming first among equal times, then the order they were added).
  List<RecipeStepEntry> get stepEntries {
    final indexed = [
      for (final (i, e) in _entries.indexed)
        if (_allowed(e) && !e.isPlaceholder) (i, e),
    ];
    int key(RecipeStepEntry e) => e.startMs ?? 1 << 40;
    indexed.sort((a, b) {
      final c = key(a.$2).compareTo(key(b.$2));
      if (c != 0) return c;
      final bloom = (b.$2.kind == RecipeStepKind.bloom ? 1 : 0).compareTo(
        a.$2.kind == RecipeStepKind.bloom ? 1 : 0,
      );
      return bloom != 0 ? bloom : a.$1.compareTo(b.$1);
    });
    return [for (final (_, e) in indexed) e];
  }

  /// Turns the guided mode on or off; turning it on fills blank times.
  void setGuided(bool on) {
    if (on == _guided) return;
    _guided = on;
    if (on) _fillBlankTimes();
    notifyListeners();
  }

  static String _fmt(int ms) => formatBrewDuration(Duration(milliseconds: ms));

  void _setIfBlank(DurationController c, int ms) {
    if (c.text.trim().isEmpty) c.text = _fmt(ms);
  }

  /// Blooming 0:00-0:10; the first pour 35 s after a Blooming or at 0:00,
  /// each pour 20 s long, the next ones 10 s after the one before.
  void _fillBlankTimes() {
    int? prevEnd;
    var prevBloom = false;
    for (final e in _entries) {
      if (!e.kind.isWater || !_allowed(e) || e.isPlaceholder) continue;
      if (e.kind == RecipeStepKind.bloom) {
        e.start.text = _fmt(0);
        _setIfBlank(e.end, 10000);
      } else {
        final gap = prevEnd == null ? 0 : (prevBloom ? 35000 : 10000);
        _setIfBlank(e.start, (prevEnd ?? 0) + gap);
        _setIfBlank(e.end, (e.startMs ?? 0) + 20000);
      }
      prevEnd = e.endMs ?? prevEnd;
      prevBloom = e.kind == RecipeStepKind.bloom;
    }
  }

  /// The kinds the "+" may add now: what the method can hold, the limits
  /// and the one-only kinds.
  List<RecipeStepKind> addable() {
    final shown = _guided ? stepEntries : pourEntries;
    if (_guided && shown.length >= maxRecipeSteps) return const [];
    int count(RecipeStepKind k) => shown.where((e) => e.kind == k).length;
    return [
      for (final k in RecipeStepKind.values)
        if (switch (k) {
          RecipeStepKind.bloom =>
            fields.contains(BrewField.bloom) && count(k) == 0,
          RecipeStepKind.pour =>
            fields.contains(BrewField.pours) && count(k) < maxPlannedPours,
          RecipeStepKind.drawdownEnd => count(k) == 0,
          _ => true,
        })
          k,
    ];
  }

  /// Adds a step of [kind] and returns its entry. A guided step starts with
  /// default times: a pour 10 s (35 s after a Blooming) after the last water
  /// step and 20 s long, Blooming 0:00-0:10, Drawdown ends 60 s after the
  /// plan's end, any other step at the last step's time.
  RecipeStepEntry add(RecipeStepKind kind) {
    final RecipeStepEntry e;
    if (kind == RecipeStepKind.bloom) {
      final lazy = _entries
          .where((o) => o.kind == kind && o.isPlaceholder)
          .firstOrNull;
      e = lazy ?? _newEntry(kind);
      if (lazy == null) _entries.add(e);
    } else {
      e = _newEntry(kind);
      _entries.add(e);
    }
    if (_guided) _defaults(e);
    notifyListeners();
    return e;
  }

  void _defaults(RecipeStepEntry e) {
    final others = [
      for (final o in stepEntries)
        if (o != e) o,
    ];
    int? lastEnd;
    var lastWaterBloom = false;
    var planEnd = 0;
    for (final o in others) {
      final t = o.endMs ?? o.startMs;
      if (t != null && t > planEnd) planEnd = t;
      if (o.kind.isWater && o.endMs != null) {
        if (lastEnd == null || o.endMs! >= lastEnd) {
          lastEnd = o.endMs;
          lastWaterBloom = o.kind == RecipeStepKind.bloom;
        }
      }
    }
    switch (e.kind) {
      case RecipeStepKind.bloom:
        e.start.text = _fmt(0);
        e.end.text = _fmt(10000);
      case RecipeStepKind.pour:
        final start = lastEnd == null
            ? 0
            : lastEnd + (lastWaterBloom ? 35000 : 10000);
        e.start.text = _fmt(start);
        e.end.text = _fmt(start + 20000);
      case RecipeStepKind.drawdownEnd:
        e.start.text = _fmt(planEnd + 60000);
      default:
        e.start.text = _fmt(planEnd);
    }
  }

  /// Removes [entry]; its controllers are disposed after the next frame
  /// (its fields are still mounted until then).
  void remove(RecipeStepEntry entry) {
    if (!_entries.remove(entry)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => entry._dispose());
    notifyListeners();
  }

  /// Moves pour [from] so that it ends at pour index [to] (grams-only mode).
  void movePour(int from, int to) {
    final pours = pourEntries;
    final moved = pours.removeAt(from);
    pours.insert(to, moved);
    final slots = [
      for (final (i, e) in _entries.indexed)
        if (pours.contains(e) || (e.kind == RecipeStepKind.pour && _allowed(e)))
          i,
    ];
    for (final (n, slot) in slots.indexed) {
      _entries[slot] = pours[n];
    }
    notifyListeners();
  }

  /// Which rule each step of the guided mode breaks (rows without a problem
  /// are absent).
  Map<RecipeStepEntry, RecipeStepProblem> problems() {
    final result = <RecipeStepEntry, RecipeStepProblem>{};
    final sorted = stepEntries;
    var waterEnd = 0;
    int? drawdown;
    for (final e in sorted) {
      final s = e.startMs;
      if (e.kind == RecipeStepKind.drawdownEnd && s != null) drawdown = s;
      if (s == null) {
        result[e] = RecipeStepProblem.timeRequired;
      } else if (e.kind.isWater) {
        final end = e.endMs;
        if (end == null) {
          result[e] = RecipeStepProblem.timeRequired;
        } else if (end <= s) {
          result[e] = RecipeStepProblem.endBeforeStart;
        } else {
          if (s < waterEnd) result[e] = RecipeStepProblem.overlap;
          waterEnd = end;
        }
      } else if (e.kind == RecipeStepKind.note && e.text.text.trim().isEmpty) {
        result[e] = RecipeStepProblem.textRequired;
      }
      if (!result.containsKey(e) && e.kind.isWater && !e.gramsValid) {
        result[e] = RecipeStepProblem.gramsInvalid;
      }
    }
    if (drawdown != null) {
      for (final e in sorted) {
        if (result.containsKey(e) || e.kind == RecipeStepKind.drawdownEnd) {
          continue;
        }
        final t = e.endMs ?? e.startMs;
        if (t != null && t > drawdown) {
          result[e] = RecipeStepProblem.afterEnd;
        }
      }
    }
    return result;
  }

  /// The planned end in ms of the typed steps (blank times ignored), null
  /// without steps.
  int? get plannedEndMs {
    final steps = stepEntries;
    if (steps.isEmpty) return null;
    var latest = 0;
    for (final e in steps) {
      final t = e.endMs ?? e.startMs ?? 0;
      if (e.kind == RecipeStepKind.drawdownEnd) return e.startMs ?? latest;
      if (t > latest) latest = t;
    }
    return latest;
  }

  /// The plan of the visible mode. Grams-only: the Blooming water and the
  /// pours that have grams, no times. Guided: every step with its times
  /// (a blank time stays null; [problems] refuses it before Save).
  RecipePlan toPlan() {
    if (!_guided) {
      final bloom = _entries
          .where((e) => e.kind == RecipeStepKind.bloom)
          .firstOrNull
          ?.gramsValue;
      return legacyRecipePlan(bloom, [
        for (final e in pourEntries) ?e.gramsValue,
      ]).only(fields);
    }
    return RecipePlan([
      for (final e in stepEntries)
        RecipeStep(
          e.kind,
          startMs: e.startMs,
          endMs: e.endMs,
          grams: e.kind.isWater ? e.gramsValue : null,
          text: e.kind == RecipeStepKind.note ? e.text.text.trim() : null,
        ),
    ]).only(fields);
  }

  @override
  void dispose() {
    for (final e in _entries) {
      e._dispose();
    }
    super.dispose();
  }
}
