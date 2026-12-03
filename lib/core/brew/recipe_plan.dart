// The recipe plan: one ordered list of steps (ADR-0049). Pure Dart.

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
