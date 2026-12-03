import 'dart:convert';

import '../equipment/brew_field.dart';
import 'brew_timing.dart' show maxBrewTime;
import 'pour_grams.dart';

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

/// Checks [p] and returns it (a guided plan sorted by time, stable). Throws
/// [ArgumentError] or [RangeError]. The only place the plan rules live.
RecipePlan checkRecipePlan(RecipePlan p) {
  final steps = p.steps;
  if (steps.length > maxRecipeSteps) {
    throw ArgumentError.value(steps.length, 'steps', 'too many');
  }
  _count(steps, RecipeStepKind.pour, maxPlannedPours);
  _count(steps, RecipeStepKind.bloom, 1);
  _count(steps, RecipeStepKind.drawdownEnd, 1);
  for (final s in steps) {
    _checkStep(s);
  }
  if (steps.isEmpty) return p;
  final timed = steps.where((s) => s.startMs != null).length;
  if (timed != 0 && timed != steps.length) {
    throw ArgumentError.value(timed, 'steps', 'times on some steps only');
  }
  return timed == 0 ? _checkGramsOnly(p) : _checkGuided(p);
}

void _count(List<RecipeStep> steps, RecipeStepKind kind, int max) {
  if (steps.where((s) => s.kind == kind).length > max) {
    throw ArgumentError.value(kind.name, 'steps', 'too many');
  }
}

/// Rules of one step that need no other step.
void _checkStep(RecipeStep s) {
  if (s.kind.isWater) {
    if (s.text != null) throw ArgumentError.value(s.text, 'text', 'not a note');
    if (s.grams case final g?) checkPourGrams(g, 'grams');
  } else if (s.kind == RecipeStepKind.note) {
    if (s.grams != null || s.endMs != null) {
      throw ArgumentError.value(s.kind.name, 'steps', 'a note has only text');
    }
    final text = s.text;
    if (text == null ||
        text.isEmpty ||
        text != text.trim() ||
        text.length > maxStepTextLength ||
        text.contains('\n') ||
        text.contains('\r')) {
      throw ArgumentError.value(text, 'text', 'not a valid note text');
    }
  } else if (s.grams != null || s.endMs != null || s.text != null) {
    throw ArgumentError.value(s.kind.name, 'steps', 'an action has no values');
  }
}

RecipePlan _checkGramsOnly(RecipePlan p) {
  for (final (i, s) in p.steps.indexed) {
    if (!s.kind.isWater) {
      throw ArgumentError.value(s.kind.name, 'steps', 'needs a time');
    }
    if (s.grams == null) throw ArgumentError.value(null, 'grams', 'missing');
    if (s.endMs != null) throw ArgumentError.value(s.endMs, 'endMs', 'no time');
    if (s.kind == RecipeStepKind.bloom && i != 0) {
      throw ArgumentError.value(i, 'steps', 'Blooming is not first');
    }
  }
  return p;
}

RecipePlan _checkGuided(RecipePlan p) {
  final limit = maxBrewTime.inMilliseconds;
  for (final s in p.steps) {
    final start = s.startMs!;
    if (start < 0 || start > limit) {
      throw RangeError.value(start, 'startMs', 'out of 0-$limit');
    }
    if (s.kind.isWater) {
      final end = s.endMs;
      if (end == null || end <= start) {
        throw ArgumentError.value(end, 'endMs', 'must be after startMs');
      }
      if (end > limit) throw RangeError.value(end, 'endMs', 'out of 0-$limit');
      if (s.kind == RecipeStepKind.bloom && start != 0) {
        throw ArgumentError.value(start, 'startMs', 'Blooming starts at 0');
      }
    }
  }
  // Stable sort by start time.
  final indexed = [for (final (i, s) in p.steps.indexed) (i, s)]
    ..sort((a, b) {
      final c = a.$2.startMs!.compareTo(b.$2.startMs!);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  final sorted = [for (final (_, s) in indexed) s];
  var waterEnd = 0;
  var firstWater = true;
  for (final s in sorted) {
    if (!s.kind.isWater) continue;
    if (s.kind == RecipeStepKind.bloom && !firstWater) {
      throw ArgumentError.value(s.startMs, 'steps', 'Blooming is not first');
    }
    if (s.startMs! < waterEnd) {
      throw ArgumentError.value(s.startMs, 'steps', 'overlaps the step before');
    }
    waterEnd = s.endMs!;
    firstWater = false;
  }
  for (final s in sorted) {
    if (s.kind != RecipeStepKind.drawdownEnd) continue;
    final last = sorted.fold<int>(
      waterEnd,
      (a, o) => o.startMs! > a ? o.startMs! : a,
    );
    if (s.startMs! < last) {
      throw ArgumentError.value(s.startMs, 'steps', 'not the last step');
    }
  }
  return RecipePlan(sorted);
}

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
