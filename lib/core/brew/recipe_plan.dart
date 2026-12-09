import 'dart:convert';

import '../equipment/brew_field.dart';
import '../utils/numbers.dart';
import 'pour_grams.dart';

export 'recipe_plan_rules.dart';

// The recipe plan: one ordered list of steps (ADR-0049). A plan without
// times is the grams-only pour plan of ADR-0047; a plan with times is a
// guided recipe. Pure Dart: forms, repositories, import and sync share the
// one rule, [checkRecipePlan].

/// Kind of a recipe step. Persisted by name inside `recipes.steps` (adding a
/// value bumps the schema).
enum RecipeStepKind {
  /// Blooming water (a timer phase).
  bloom,

  /// A pour (a timer phase).
  pour,

  /// Fixed action: swirl.
  swirl,

  /// Fixed action: stir.
  stir,

  /// Fixed action: press.
  press,

  /// Fixed action: flip (invert).
  invert,

  /// Fixed action: steep.
  steep,

  /// Fixed action: the drawdown ends (the last step of a guided plan).
  drawdownEnd,

  /// Free text typed by the user.
  note;

  /// Whether this step pours water (bloom or pour).
  bool get isWater => this == bloom || this == pour;
}

/// Most steps a recipe holds ([maxPlannedPours] still caps the pours).
const int maxRecipeSteps = 60;

/// Longest note text.
const int maxStepTextLength = 80;

/// One step of a recipe plan (immutable).
class RecipeStep {
  /// Creates a step.
  const RecipeStep(
    this.kind, {
    this.startMs,
    this.endMs,
    this.grams,
    this.text,
  });

  /// What the step is.
  final RecipeStepKind kind;

  /// Planned start in ms from Start; null in a grams-only plan.
  final int? startMs;

  /// Planned end in ms (water steps of a guided plan).
  final int? endMs;

  /// Planned grams (water steps only).
  final double? grams;

  /// The note's text (notes only).
  final String? text;

  /// Reads a step from JSON. Strict: throws [FormatException] on anything
  /// malformed (not an object, unknown key or kind, wrong value type).
  static RecipeStep fromJson(Object? json) {
    if (json is! Map) throw const FormatException('step is not an object');
    for (final key in json.keys) {
      if (!_keys.contains(key)) {
        throw FormatException('unknown step key $key');
      }
    }
    final kindName = json['kind'];
    final kind = kindName is String
        ? RecipeStepKind.values.asNameMap()[kindName]
        : null;
    if (kind == null) throw FormatException('unknown step kind $kindName');
    final text = json['text'];
    if (text != null && text is! String) {
      throw const FormatException('step text is not text');
    }
    return RecipeStep(
      kind,
      startMs: _int(json['startMs'], 'startMs'),
      endMs: _int(json['endMs'], 'endMs'),
      grams: _double(json['grams']),
      text: text as String?,
    );
  }

  /// The JSON form: keys kind, startMs, endMs, grams, text in this order,
  /// null keys left out.
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'startMs': ?startMs,
    'endMs': ?endMs,
    'grams': ?grams,
    'text': ?text,
  };

  static const Set<String> _keys = {
    'kind',
    'startMs',
    'endMs',
    'grams',
    'text',
  };

  static int? _int(Object? v, String name) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is double && v.isFinite && v == v.roundToDouble()) return v.toInt();
    throw FormatException('step $name is not a whole number');
  }

  static double? _double(Object? v) {
    if (v == null) return null;
    if (v is num && v.isFinite) return v.toDouble();
    throw const FormatException('step grams is not a number');
  }

  @override
  bool operator ==(Object other) =>
      other is RecipeStep &&
      other.kind == kind &&
      other.startMs == startMs &&
      other.endMs == endMs &&
      other.grams == grams &&
      other.text == text;

  @override
  int get hashCode => Object.hash(kind, startMs, endMs, grams, text);

  @override
  String toString() => 'RecipeStep(${toJson()})';
}

/// A recipe's plan: an ordered list of steps (immutable).
class RecipePlan {
  /// Creates a plan.
  const RecipePlan([this.steps = const []]);

  /// The steps, in order (time order in a checked guided plan).
  final List<RecipeStep> steps;

  /// Whether nothing is planned.
  bool get isEmpty => steps.isEmpty;

  /// Whether the steps have times (a guided recipe). A checked plan has
  /// times on all steps or on none.
  bool get isGuided => steps.any((s) => s.startMs != null);

  /// The Blooming step's grams, if planned.
  double? get bloomGrams => _water(RecipeStepKind.bloom).firstOrNull?.grams;

  /// The grams of each pour step, in order.
  List<double?> get pourGrams => [
    for (final s in _water(RecipeStepKind.pour)) s.grams,
  ];

  /// The planned water (every water step), rounded to 0.1 g; null when a
  /// water step has no grams or there is no water step.
  double? get total {
    final water = steps.where((s) => s.kind.isWater).toList();
    if (water.isEmpty || water.any((s) => s.grams == null)) return null;
    return roundGrams(water.fold<double>(0, (a, s) => a + s.grams!));
  }

  /// The planned end in ms: the Drawdown ends time, else the latest end or
  /// start; null in a grams-only plan.
  int? get endMs {
    if (!isGuided) return null;
    for (final s in steps) {
      if (s.kind == RecipeStepKind.drawdownEnd) return s.startMs;
    }
    var latest = 0;
    for (final s in steps) {
      final t = s.endMs ?? s.startMs ?? 0;
      if (t > latest) latest = t;
    }
    return latest;
  }

  Iterable<RecipeStep> _water(RecipeStepKind kind) =>
      steps.where((s) => s.kind == kind);

  /// This plan without the water steps the method lacks: Blooming needs
  /// [BrewField.bloom], pours need [BrewField.pours]; actions and notes fit
  /// every method.
  RecipePlan only(Set<BrewField> fields) {
    final keep = [
      for (final s in steps)
        if ((s.kind != RecipeStepKind.bloom ||
                fields.contains(BrewField.bloom)) &&
            (s.kind != RecipeStepKind.pour || fields.contains(BrewField.pours)))
          s,
    ];
    return keep.length == steps.length ? this : RecipePlan(keep);
  }

  @override
  bool operator ==(Object other) =>
      other is RecipePlan &&
      other.steps.length == steps.length &&
      [for (var i = 0; i < steps.length; i++) i]
          .every((i) => other.steps[i] == steps[i]);

  @override
  int get hashCode => Object.hashAll(steps);

  @override
  String toString() => 'RecipePlan($steps)';
}

/// The v16 plan (ADR-0047): the bloom water and the pours, grams only.
RecipePlan legacyRecipePlan(double? bloomGrams, List<double>? pourGrams) =>
    RecipePlan([
      if (bloomGrams != null)
        RecipeStep(RecipeStepKind.bloom, grams: bloomGrams),
      for (final g in pourGrams ?? const <double>[])
        RecipeStep(RecipeStepKind.pour, grams: g),
    ]);

/// Converts a recipe JSON map of schema 16 (an export row, a sync baseline)
/// or of a dataset of schema 2 to the plan shape: removes `bloomPourGrams`
/// and `pourGrams` and, when either was set, adds `steps`. Returns a new
/// map. Throws [FormatException] when the map has `steps` and a legacy key,
/// or a legacy key has the wrong type.
Map<String, Object?> upgradeLegacyRecipeJson(Map<String, Object?> json) {
  const keys = ['bloomPourGrams', 'pourGrams'];
  if (!keys.any(json.containsKey)) return {...json};
  if (json.containsKey('steps')) {
    throw const FormatException('steps and legacy plan keys together');
  }
  final bloom = json['bloomPourGrams'];
  final pours = json['pourGrams'];
  if (bloom != null && (bloom is! num || !bloom.isFinite)) {
    throw const FormatException('bloomPourGrams is not a number');
  }
  if (pours != null && pours is! List) {
    throw const FormatException('pourGrams is not a list');
  }
  final plan = legacyRecipePlan((bloom as num?)?.toDouble(), [
    for (final g in (pours as List?) ?? const [])
      ?(g is num ? g.toDouble() : null),
  ]);
  return {
    for (final e in json.entries)
      if (!keys.contains(e.key)) e.key: e.value,
    'steps': plan.isEmpty ? null : [for (final s in plan.steps) s.toJson()],
  };
}

/// [upgradeLegacyRecipeJson] on a sync baseline (the content string sync
/// stored). A text that is not a JSON object is returned unchanged.
String upgradeLegacyRecipeBaseline(String baseline) {
  final Object? decoded;
  try {
    decoded = jsonDecode(baseline);
  } on FormatException {
    return baseline;
  }
  if (decoded is! Map<String, Object?>) return baseline;
  return jsonEncode(upgradeLegacyRecipeJson(decoded));
}
